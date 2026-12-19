import hashlib
import http.cookiejar
import http.server
import json
import sys
import threading
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

root = Path("/srv/media")
torrents = root / "downloads/torrent"
clients = {
    "sonarr": (8989, "v3", "tvCategory", "tv"),
    "radarr": (7878, "v3", "movieCategory", "movies"),
    "lidarr": (8686, "v1", "musicCategory", "music"),
    "prowlarr": (9696, "v1", "category", "prowlarr"),
}


def fixture_key(name):
    return hashlib.sha256(f"test-{name}".encode()).hexdigest()[:32]


if sys.argv[1] == "application-settings":
    if not Path("/run/fixture/media.json").is_file():
        sys.exit("Only available in the synthetic media VM")
    state = Path("/var/lib/sanctum-media")
    for name in clients:
        path = state / name / "config.xml"
        tree = ET.parse(path)
        field = tree.find("ApiKey")
        if field is None:
            field = ET.SubElement(tree.getroot(), "ApiKey")
        field.text = fixture_key(name)
        tree.write(path, encoding="utf-8")
    settings = state / "seerr/settings.json"
    data = json.loads(settings.read_text())
    data["main"]["apiKey"] = fixture_key("seerr")
    settings.write_text(json.dumps(data))
    sys.exit(0)


def api(name, port, path, data=None):
    key = fixture_key(name)
    headers = {"X-Emby-Token" if name == "jellyfin" else "X-Api-Key": key}
    if data is not None:
        headers["Content-Type"] = "application/json"
        data = json.dumps(data).encode()
    req = urllib.request.Request(
        f"http://127.0.0.1:{port}/{path}", headers=headers, data=data
    )
    with urllib.request.urlopen(req, timeout=10) as response:
        return json.load(response)


def verify_apps():
    for name, (port, version, field, category) in clients.items():
        base = f"api/{version}"
        (client,) = api(name, port, f"{base}/downloadclient")
        assert client["implementationName"] == "qBittorrent", name
        values = {item["name"]: item.get("value") for item in client["fields"]}
        assert values[field] == category and int(values["port"]) == 8888, name
        if name != "prowlarr":
            (folder,) = api(name, port, f"{base}/rootfolder")
            assert folder["path"] == str(root / category), name
            assert api(name, port, f"{base}/config/mediamanagement")[
                "copyUsingHardlinks"
            ], name
    folders = api("jellyfin", 8096, "Library/VirtualFolders")
    assert {p for f in folders for p in f["Locations"]} == {
        str(root / name) for name in ("movies", "music", "tv")
    }
    admin = next(
        user
        for user in api("jellyfin", 8096, "Users")
        if user["Name"] == "fixture-admin"
    )
    identity = Path("/root/original-admin")
    if sys.argv[1] == "initialize":
        identity.write_text(admin["Id"])
        api("lidarr", 8686, "api/v1/tag", {"label": "preserve-fixture"})
    assert admin["Id"] == identity.read_text()
    assert any(
        tag["label"] == "preserve-fixture" for tag in api("lidarr", 8686, "api/v1/tag")
    )
    for name in ["sonarr", "radarr"]:
        connections = api("seerr", 5055, f"api/v1/settings/{name}")
        assert len(connections) == 1 and connections[0]["port"] == clients[name][0], (
            name
        )


session = urllib.request.build_opener(
    urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar())
)
url = "http://127.0.0.1:8888/api/v2/"
login = urllib.parse.urlencode(
    {"username": "fixture", "password": "adminadmin"}
).encode()
with session.open(url + "auth/login", login, timeout=5) as response:
    assert "Set-Cookie" in response.headers, "qBittorrent login failed"
preferences = json.load(session.open(url + "app/preferences", timeout=5))
assert preferences["auto_tmm_enabled"] and preferences["temp_path_enabled"]
assert Path(preferences["save_path"]) == torrents / "default"
assert Path(preferences["temp_path"]) == torrents / "temp"
categories = json.load(session.open(url + "torrents/categories", timeout=5))
assert {k: Path(v["savePath"]) for k, v in categories.items()} == {
    c: torrents / c for _, _, _, c in clients.values()
}

if sys.argv[1] == "download":
    body = b"synthetic audio\n" * 512
    data = Path("/tmp/fixture.wav")
    data.write_bytes(body)
    with http.server.ThreadingHTTPServer(
        ("127.0.0.1", 0), http.server.SimpleHTTPRequestHandler
    ) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        seed = f"http://127.0.0.1:{server.server_port}/{data.name}".encode()
        info = f"d6:lengthi{len(body)}e4:name11:fixture.wav12:piece lengthi16384e6:pieces20:".encode()
        info += hashlib.sha1(body).digest() + b"7:privatei1ee"
        torrent = (
            b"d4:info"
            + info
            + b"8:url-list"
            + str(len(seed)).encode()
            + b":"
            + seed
            + b"e"
        )
        boundary = b"sanctum-fixture"
        form = b'--sanctum-fixture\r\nContent-Disposition: form-data; name="category"\r\n\r\nmusic\r\n'
        form += b'--sanctum-fixture\r\nContent-Disposition: form-data; name="torrents"; filename="test.torrent"\r\nContent-Type: application/x-bittorrent\r\n\r\n'
        req = urllib.request.Request(
            url + "torrents/add", form + torrent + b"\r\n--" + boundary + b"--\r\n"
        )
        req.add_header(
            "Content-Type", "multipart/form-data; boundary=" + boundary.decode()
        )
        with session.open(req, timeout=5) as response:
            assert response.status == 200
        target = torrents / "music" / data.name
        deadline = time.monotonic() + 40
        while time.monotonic() < deadline and not target.exists():
            threading.Event().wait(0.5)
        assert target.read_bytes() == body
else:
    verify_apps()
    if sys.argv[1] == "seed":
        (item,) = json.load(session.open(url + "torrents/info", timeout=5))
        assert (
            item["auto_tmm"] and item["progress"] == 1 and item["category"] == "music"
        )
        assert Path(item["save_path"]) == torrents / "music"
    else:
        assert json.load(session.open(url + "torrents/info", timeout=5)) == []

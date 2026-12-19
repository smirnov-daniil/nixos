import hashlib
import http.cookiejar
import http.server
import json
import sqlite3
import sys
import threading
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

layout = json.loads(Path("/etc/fixture-layout.json").read_text())
root = Path(layout["mediaDir"])
ports = layout["ports"]
torrents = Path(layout["torrent"])
clients = {
    "sonarr": ("v3", "tvCategory", "tv"),
    "radarr": ("v3", "movieCategory", "movies"),
    "lidarr": ("v1", "musicCategory", "music"),
    "prowlarr": ("v1", "category", "prowlarr"),
}


def fixture_key(name):
    return hashlib.sha256(f"test-{name}".encode()).hexdigest()[:32]


if sys.argv[1] == "application-settings":
    if not Path("/run/fixture/media.json").is_file():
        sys.exit("Only available in the synthetic media VM")
    state = Path(layout["stateDir"])
    with sqlite3.connect(f"file:{state}/prowlarr/prowlarr.db?mode=ro", uri=True) as db:
        db.execute("SELECT Id FROM Tags LIMIT 0")
        db.execute("SELECT Id,Name,Tags FROM Indexers LIMIT 0")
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


def api(name, path, data=None):
    key = fixture_key(name)
    headers = {"X-Emby-Token" if name == "jellyfin" else "X-Api-Key": key}
    if data is not None:
        headers["Content-Type"] = "application/json"
        data = json.dumps(data).encode()
    req = urllib.request.Request(
        f"http://127.0.0.1:{ports[name]}/{path}", headers=headers, data=data
    )
    with urllib.request.urlopen(req, timeout=10) as response:
        return json.load(response)


if sys.argv[1] == "plugins":
    active = {item["Name"] for item in api("jellyfin", "Plugins") if item["Status"] == "Active"}
    expected = {"File Transformation", "Intro Skipper", "JavaScript Injector", "Jellyfin Enhanced", "Media Bar"}
    assert expected <= active, sorted(active)
    sys.exit(0)


def verify_apps():
    for name, (version, field, category) in clients.items():
        base = f"api/{version}"
        (client,) = api(name, f"{base}/downloadclient")
        assert client["implementationName"] == "qBittorrent", name
        values = {item["name"]: item.get("value") for item in client["fields"]}
        assert values[field] == category and int(values["port"]) == ports["qbittorrent"], name
        if name != "prowlarr":
            (folder,) = api(name, f"{base}/rootfolder")
            assert folder["path"] == str(root / category), name
            assert api(name, f"{base}/config/mediamanagement")[
                "copyUsingHardlinks"
            ], name
    profiles = api("lidarr", "api/v1/metadataprofile")
    assert {"Standard", "None"} <= {profile["name"] for profile in profiles}
    folders = api("jellyfin", "Library/VirtualFolders")
    assert {p for f in folders for p in f["Locations"]} == {
        str(root / name) for name in ("movies", "music", "tv")
    }
    admin = next(
        user
        for user in api("jellyfin", "Users")
        if user["Name"] == layout["jellyfinAdmin"]
    )
    identity = Path("/root/original-admin")
    if sys.argv[1] == "initialize":
        assert Path("/run/fixture/media.json").is_file()
        assert len(layout["xmlCredentials"]) == len(clients)
        for credential in layout["xmlCredentials"]:
            label, filename = credential.split(":", 1)
            name = label.removesuffix(".xml")
            assert name in clients and ET.parse(filename).findtext("ApiKey") == fixture_key(name)
        identity.write_text(admin["Id"])
        api("lidarr", "api/v1/tag", {"label": "preserve-fixture"})
    assert admin["Id"] == identity.read_text()
    assert any(
        tag["label"] == "preserve-fixture" for tag in api("lidarr", "api/v1/tag")
    )
    for name in ["sonarr", "radarr"]:
        connections = api("seerr", f"api/v1/settings/{name}")
        assert len(connections) == 1 and connections[0]["port"] == ports[name], (
            name
        )


session = urllib.request.build_opener(
    urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar())
)
url = f"http://127.0.0.1:{ports['qbittorrent']}/api/v2/"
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
    c: torrents / c for _, _, c in clients.values()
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

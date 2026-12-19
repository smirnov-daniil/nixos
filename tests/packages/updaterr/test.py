import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

writes = []
quality = {"quality": {"name": "Bluray-1080p", "resolution": 1080}}
movie = {
    "id": 7, "title": "Sample", "hasFile": True, "originalLanguage": {"name": "English"},
    "movieFile": {"id": 8, "quality": quality, "mediaInfo": {"audioLanguages": "eng"}},
}
release = {
    "guid": "sample", "title": "Sample.1080p.RUS.ENG", "quality": quality,
    "protocol": "torrent", "indexerId": 1, "indexer": "Test", "seeders": 30,
    "size": 2**24, "magnetUrl": "magnet:?xt=urn:btih:" + "0" * 40,
}


preferred = dict(release, guid="puchkov", title="Sample.1080p.RUS.ENG.[Гоблин]", seeders=7, size=2**25)
second = "second" in sys.argv
manual = "manual" in sys.argv
if second:
    movie["movieFile"]["mediaInfo"]["audioLanguages"] = "rus / eng"


class Peer(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        path = self.path.split("?")[0]
        if path.startswith("/api/v3/"):
            assert self.headers["X-Api-Key"] == "fixture"
        data = {
            "/api/v3/system/status": {"version": "test"},
            "/api/v3/movie/7": movie,
            "/api/v3/movie": [movie],
            "/api/v3/series": [],
            "/api/v3/release": [release, preferred],
            "/api/v2/app/version": "v5.3.1",
            "/api/v2/torrents/categories": {"updaterr": {}},
        }
        self.send_response(200)
        self.end_headers()
        self.wfile.write(json.dumps(data[path]).encode())

    def do_POST(self):
        self.rfile.read(int(self.headers.get("Content-Length", 0)))
        self.send_response(200)
        if self.path == "/api/v2/auth/login":
            self.send_header("Set-Cookie", "QBT_SID_test=test; Path=/")
        else:
            writes.append(self.path)
        self.end_headers()
        self.wfile.write(b"Ok.")


def api(path, method="GET", status=200):
    req = Request(f"http://127.0.0.1:{port}/api/{path}", method=method)
    try:
        with urlopen(req, timeout=3) as response:
            assert response.status == status
            return json.load(response)
    except HTTPError as error:
        assert error.code == status, (path, error.code, error.read())


with tempfile.TemporaryDirectory() as tmp, ThreadingHTTPServer(("127.0.0.1", 0), Peer) as peer:
    threading.Thread(target=peer.serve_forever, daemon=True).start()
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    url = f"http://127.0.0.1:{peer.server_port}"
    root = Path(tmp)
    if manual:
        (root / "state.json").write_text(json.dumps({
            "items": {"radarr:7": {"watch": {"auto": True}}},
            "settings": {"autoGrab": "any"},
        }))
    shutil.copyfile("donor.mkv" if second else "original.mkv", root / "sample.mkv")
    movie["movieFile"]["path"] = str(root / "sample.mkv")
    (root / "updaterr-qbit").write_text(json.dumps({"username": "test", "password": "test"}))
    (root / "fixture.xml").write_text("<Config><ApiKey>fixture</ApiKey></Config>")
    env = dict(PATH=os.environ["PATH"], PORT=str(port), UPDATERR_POLICY=sys.argv[1], DATA_DIR=tmp, STAGING_DIR=tmp, LIBRARY_ROOTS=json.dumps([tmp]),
               CREDENTIALS_DIRECTORY=tmp, QBIT_URL=url, RADARR_URL=url, SONARR_URL=url,
               RADARR_CONFIG=str(root / "fixture.xml"), SONARR_CONFIG=str(root / "fixture.xml"))
    proc = subprocess.Popen(["updaterr"], env=env)
    try:
        for _ in range(150):
            assert proc.poll() is None
            try:
                proposals = api("proposals")
                if proposals and (manual or writes):
                    break
            except URLError:
                pass
            time.sleep(0.1)
        else:
            raise AssertionError(api("log"))
        settings = api("settings")["settings"]
        assert settings["mergeOnly"]
        assert settings["language"] == "ru" and settings["autoGrab"] == ("off" if manual else "any")
        assert settings["addGoblinTrack"]
        assert settings["autoMinSeeders"] == settings["minSeeders"] == 4
        assert settings["mergeMaxDonorGB"] == 18 and settings["maxEpisodeSizeGB"] == 6
        api("settings", "PUT", 403)
        api("syncfix-all", "POST", 403)
        api("backups/test/delete", "POST", 403)
        candidate = proposals[0]["candidates"][0]
        assert candidate["kind"] == "merge" and candidate["mergeLang"] == "ru"
        assert candidate["title"] == preferred["title"]
        if second:
            assert len(proposals[0]["candidates"]) == 1
        if manual:
            assert writes == []
            api(f"proposals/{proposals[0]['id']}/grab/{candidate['cid']}", "POST")
        assert writes == ["/api/v2/torrents/add"]
    finally:
        proc.terminate()
        proc.wait(timeout=5)
        peer.shutdown()

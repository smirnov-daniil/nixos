import json
import os
import runpy
import secrets
import sqlite3
import subprocess
import sys
from unittest.mock import patch
from pathlib import Path


snapshot, report, client, restic = sys.argv[1:]
root = Path("state").resolve()
sources = ("lidarr/lidarr.db", "sonarr/sonarr.db", "radarr/radarr.db", "prowlarr/prowlarr.db",
           "jellyfin/data/data/jellyfin.db", "seerr/db/db.sqlite3", "bazarr/db/bazarr.db")
connections = []
for path in sources:
    source = root / path
    source.parent.mkdir(parents=True)
    db = sqlite3.connect(source)
    db.execute("PRAGMA journal_mode=WAL")
    db.execute("CREATE TABLE fixture(value)")
    db.execute("INSERT INTO fixture VALUES (?)", (path,))
    db.commit()
    db.execute("INSERT INTO fixture VALUES ('pending')")
    connections.append(db)
Path("sqlite.json").write_text(json.dumps({
    "required": {path.split("/")[0]: str(root / path) for path in sources},
    "optional": {"absent": str(root / "absent.db"), "other": str(root / sources[0])},
}))
backup = [sys.executable, snapshot, "sqlite.json", "output"]
work = Path("output")
work.mkdir(mode=0o700)
(work / "absent.db").touch()
(work / "jellystat.dump").touch()
sentinel = work / "unrelated"
sentinel.touch()
assert subprocess.run(backup, stderr=subprocess.PIPE).returncode and sentinel.exists()
sentinel.unlink()
link = work / "sonarr.db"
link.symlink_to(root / sources[0])
assert subprocess.run(backup, stderr=subprocess.PIPE).returncode and link.is_symlink()
link.unlink()
subprocess.run(backup, check=True)
assert not (work / "jellystat.dump").exists()
assert Path("output/other.db").exists() and not Path("output/absent.db").exists()
for path in sources:
    db = sqlite3.connect("output/" + path.split("/")[0] + ".db")
    assert db.execute("SELECT value FROM fixture").fetchall() == [(path,)]
    db.close()
for db in connections:
    db.close()

Path("report.json").write_text(json.dumps({
    "displayName": "Test", "mediaDir": str(root), "proxy": None, "scrutiny": None, "updaterr": None,
    "active": [], "jobs": [], "api": {},
}))
subprocess.run([sys.executable, report, "report.json"], check=True, env={"STATE_DIRECTORY": str(root)})
state = json.loads((root / "status.json").read_text())
assert state["added"] == [] and not any("API" in item or "Media proxy" in item for item in state["issues"])
checks = runpy.run_path(report)
summarize = checks["summarize"]
drive = {"device": {"device_name": "sda", "device_status": 0}, "smart": {"temperature": 42}}
data = {"data": {"summary": {"a": drive}}}
assert checks["disk_issues"](data) == []
drive["device"]["device_status"] = 1
assert checks["disk_issues"](data) == ["SMART sda"]
items = [{"label": str(i), "current": {"tier": i, "preferredAudio": i == 3}} for i in range(4)]
jobs = [{"id": "a", "state": "done", "need": "ru", "warning": "partial", "results": [
            {"ok": True, "added": {"lang": "ru"}, "fileId": 10},
            {"ok": False}, {"ok": True, "skipped": True}]},
        {"id": "b", "state": "failed", "need": "ru"}, {"id": "c", "state": "done", "need": "ru"}]
assert summarize(items, jobs) == {"missingRussian": ["0", "1"], "goblin": ["3"], "added": ["a/10"], "partial": ["a"]}

for app in ("lidarr", "radarr", "sonarr"):
    Path(app + ".xml").write_text("<Config><ApiKey>fixture</ApiKey></Config>")
api = "http://127.0.0.1:19000/api/v3"
def queue(req):
    assert req.get_header("X-api-key") == "fixture"
    if req.full_url == api + "/queue?page=1&pageSize=100":
        return {"page": 1, "totalRecords": 101, "records": [{}] * 100}
    assert req.full_url == api + "/queue?page=2&pageSize=100"
    return {"page": 2, "totalRecords": 101, "records": [
        {"trackedDownloadState": "importBlocked", "trackedDownloadStatus": "warning"}
    ]}


issues = checks["import_issues"]
with patch.dict(os.environ, CREDENTIALS_DIRECTORY=str(Path.cwd())), patch.dict(issues.__globals__, fetch=queue):
    assert issues("radarr", api) == ["radarr ошибки импорта 1"]

for mode, names in [("unpackerr", ["UN_LIDARR_0_API_KEY", "UN_RADARR_0_API_KEY", "UN_SONARR_0_API_KEY"]),
                    ("recyclarr", ["SONARR_API_KEY", "RADARR_API_KEY"])]:
    apps = "sonarr,radarr" + (",lidarr" if mode == "unpackerr" else "")
    subprocess.run([sys.executable, client, mode, apps, sys.executable, "-c",
                    "import sys,os;assert all(os.environ[k]=='fixture' for k in sys.argv[1:])", *names],
                   env={"CREDENTIALS_DIRECTORY": str(Path.cwd())}, check=True)


env = dict(os.environ, RESTIC_REPOSITORY=str(Path("repo").resolve()), RESTIC_PASSWORD=secrets.token_urlsafe(),
           RESTIC_CACHE_DIR=str(Path("cache").resolve()))
for command in (["init"], ["backup", "output"], ["check", "--read-data"], ["restore", "latest", "--target", "restored"]):
    subprocess.run([restic, *command], check=True, env=env)
for db in Path("output").iterdir():
    assert db.read_bytes() == (Path("restored") / db).read_bytes()
subprocess.run(backup + ["--cleanup"], check=True)
subprocess.run(backup + ["--cleanup"], check=True)
assert not work.exists()

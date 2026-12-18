import runpy
import sys
import fastbencode

m = runpy.run_path(sys.argv[1])
gib = m["GIB"]
rows = [dict(artist="Ёлка", album="Альбом", title=f"Песня {i}", seconds="180", status="missing")
        for i in range(7)]
single = dict(rows[0], artist="Other")
plan = m["plan"](rows + [single, single], {("елка", "песня0")}, set())
assert plan["album"] == [rows[1:]]
assert plan["song"] == [[single]]
assert not m["plan"](rows, set(), {("елка", "альбом")})["album"]
jobs = []
for r in rows[:5]:
    assert m["reserve"](jobs, "album", [r], gib, 120 * gib)
assert not m["reserve"](jobs, "album", [rows[6]], gib, 120 * gib)
assert not m["reserve"](jobs, "song", [rows[1]], gib, 120 * gib)
assert not m["reserve"](jobs, "song", [single], gib, 111 * gib)
assert m["reserve"](jobs, "song", [single], gib, 112 * gib)
for i in range(19):
    assert m["reserve"](jobs, "song", [dict(single, title=f"single {i}")], 1000, 130 * gib)
assert not m["reserve"](jobs, "song", [rows[-1]], 1000, 130 * gib)
item = dict(filename="Other - Песня 0.flac", length=180, size=24000000)
response = [dict(hasFreeUploadSlot=True, username="peer", files=[item])]
assert m["choose"]([single], response)[2] == item
item["length"] = 220
assert m["choose"]([single], response) is None
files = [{b"path": [(r["title"] + ".flac").encode()], b"length": 123456} for r in rows]
def check():
    return m["metadata"](fastbencode.bencode({b"info": {b"name": b"album", b"files": files}}), rows)
assert check()[0] == 7 * 123456
files[0][b"length"] = 3 * gib
assert not check()
files[0][b"length"] = 1
files[0][b"path"].insert(0, b"..")
assert not check()

if len(sys.argv) > 2:
    import os
    import subprocess
    import time
    from pathlib import Path
    import requests

    root = Path.cwd()
    os.environ.update(CREDENTIALS_DIRECTORY=str(root), SLSKD_NO_CONNECT="true")
    (root / "music-fetch").write_bytes(os.urandom(48))
    for app, exe in zip(["tai-albums", "tai-soul"], sys.argv[2:], strict=True):
        folder = root / app
        folder.mkdir()
        runner = """import runpy,sys,pathlib
m=runpy.run_path(sys.argv[1])
m["daemon"].__globals__.update(ALBUMS=pathlib.Path.cwd(), SONGS=pathlib.Path.cwd())
m["daemon"](*sys.argv[2:])"""
        proc = subprocess.Popen([sys.executable, "-I", "-B", "-c", runner, sys.argv[1], app, exe],
                                cwd=folder, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            for i in range(120):
                assert proc.poll() is None, (app, proc.returncode)
                try:
                    if app == "tai-albums":
                        data = {"username": "local", "password": m["secret"]("qb")}
                        response = m["request"](m["QB"] + "auth/login", data=data,
                                                headers={"Referer": "http://127.0.0.1:8896/"})
                        assert response.cookies
                        assert m["request"](m["QB"] + "torrents/info").json() == []
                    else:
                        assert "isLoggedIn" in m["sl"]("server").json()
                    break
                except requests.ConnectionError:
                    time.sleep(0.25)
            else:
                raise TimeoutError(app)
        finally:
            proc.terminate()
            proc.wait(timeout=20)

from types import SimpleNamespace
from unittest.mock import patch

def responses(path, **kw):
    if path == "searches":
        return SimpleNamespace(json=lambda: [])
    if path.endswith("/responses"):
        assert len(polls) == 3
        return SimpleNamespace(json=lambda: response_list)
    polls.append(path)
    return SimpleNamespace(json=lambda: {"isComplete": len(polls) == 3})


polls = []
item["length"] = 180
response_list = [dict(hasFreeUploadSlot=True, username="peer", files=[item])]
with patch.dict(m["soul"].__globals__, sl=responses), patch("time.sleep"):
    assert m["soul"]([single])[0] == item["size"]


def cached(path, **kw):
    if path == "searches":
        assert not kw
        return SimpleNamespace(json=lambda: [dict(id="old", isComplete=True, searchText="Other Песня 0", responseCount=1)])
    assert path == "searches/old/responses"
    return SimpleNamespace(json=lambda: response_list)


with patch.dict(m["soul"].__globals__, sl=cached):
    assert m["soul"]([single])[0] == item["size"]

def indexer_api(url, **kw):
    if url.endswith("/indexer"):
        return SimpleNamespace(json=lambda: [
            dict(name="NoNaMe ClubL", id=3, enable=True),
            dict(name="RuTracker", id=1, enable=True),
            dict(name="NoNaMe Club", id=8, enable=True),
            dict(name="NoNaMe Club", id=9, enable=False),
            dict(name="Other", id=7, enable=True),
        ])
    if url.endswith("/8/api"):
        return SimpleNamespace(content=b"<rss><channel/></rss>")
    raise m["requests"].HTTPError(response=SimpleNamespace(status_code=429))


with patch.dict(m["torrent"].__globals__, request=indexer_api, header=lambda app: {}):
    assert m["indexers"]() == [8, 3, 1]
    stats = {}
    assert m["torrent"](rows, [8, 3, 1], stats) is None
    assert stats == {"index_8": 200, "index_3": 429, "index_1": 429}
    try:
        m["torrent"](rows, [1], {})
    except m["Unavailable"]:
        pass
    else:
        raise AssertionError

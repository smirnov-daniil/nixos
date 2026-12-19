import csv
import hashlib
import json
import os
import subprocess
import time
import runpy
import sys
import tempfile
from pathlib import Path

import fastbencode

m = runpy.run_module(sys.argv[1])
assert m["MEDIA"] == Path("/srv/fixture")
assert m["PROW"] == "http://127.0.0.1:19696"
assert m["CONFIG"]["lidarrApi"] == "http://127.0.0.1:18686/api/v1"
assert m["TARGET"] == Path("/srv/fixture/music/Yandex")
assert m["ALBUMS"] == Path("/srv/fixture/likes/tai-albums")
assert m["LIKES"] == Path("/var/lib/tai-yandex-music/likes.csv")
assert m["STATE"] == Path("/var/lib/tai-music-fetch")
gib = m["GIB"]
rows = [dict(artist="Ёлка", album="Альбом", title=f"Песня {i}", seconds="180", status="missing")
        for i in range(7)]
single = dict(rows[0], artist="Other")
plan = m["plan"](rows + [single, single], {("елка", "песня0"): [("альбом", 180, "x")]}, set())
assert plan["album"] == [rows[1:]]
assert plan["song"] == [[single]]
partial = m["plan"](rows, {}, {("елка", "альбом")})
assert not partial["album"] and partial["song"] == [[row] for row in rows]
duet = dict(rows[0], artist="Other, Ёлка", artists=json.dumps(["Other", "Ёлка"]))
different = dict(duet, seconds="220")
existing = {("елка", "песня0"): [("альбом", 180, "x")]}
assert m["plan"]([duet, different], existing, set())["song"] == [[different]]
assert m["plan"]([duet, dict(rows[0], status="matched")], {}, set())["song"] == []
assert m["plan"]([duet, dict(rows[0], status="ambiguous")], {}, set())["song"] == []
assert m["overlaps"]([{"rows": [duet]}], [rows[0]])
assert not m["overlaps"]([{"rows": [duet]}], [different])
jobs = []
for r in rows[:5]:
    assert m["reserve"](jobs, "album", [r], gib, 120 * gib, "fixture")
assert not m["reserve"](jobs, "album", [rows[6]], gib, 120 * gib, "fixture")
assert not m["reserve"](jobs, "song", [rows[1]], gib, 120 * gib, "fixture")
assert not m["reserve"](jobs, "song", [single], gib, 111 * gib, "fixture")
assert m["reserve"](jobs, "song", [single], gib, 112 * gib, "fixture")
for i in range(19):
    assert m["reserve"](jobs, "song", [dict(single, title=f"single {i}")], 1000, 130 * gib, "fixture")
assert not m["reserve"](jobs, "song", [rows[-1]], 1000, 130 * gib, "fixture")
item = dict(filename="Other - Песня 0.flac", length=180, size=24000000)
response = [dict(hasFreeUploadSlot=True, username="peer", files=[item])]
assert m["choose"]([single], response)[2] == item
item["size"] = 126 * 1024 ** 2
assert m["choose"]([single], response) is None
item["size"] = 24000000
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
    import requests

    def check_local_torrent(folder):
        body = b"fixture audio" * 100
        info = {b"name": b"sample.flac", b"private": 1, b"length": len(body),
                b"piece length": 16384, b"pieces": hashlib.sha1(body).digest()}
        digest = hashlib.sha1(fastbencode.bencode(info)).hexdigest()
        raw = fastbencode.bencode({b"announce": b"http://127.0.0.1:1/announce", b"info": info})
        dest = folder / digest
        dest.mkdir()
        (dest / "sample.flac").write_bytes(body)
        m["request"](m["QB"] + "torrents/add", data={"savepath": str(dest)},
                     files={"torrents": ("fixture.torrent", raw)})
        stats = {}
        for _ in range(60):
            torrents = m["request"](m["QB"] + "torrents/info").json()
            if m["completed_albums"](torrents, stats) == [m["ALBUMS"] / digest]:
                assert stats["album_states"] == {"ready": 1}
                return
            time.sleep(0.25)
        raise AssertionError(stats)

    root = Path.cwd()
    os.environ.update(CREDENTIALS_DIRECTORY=str(root), SLSKD_NO_CONNECT="true")
    (root / "music-fetch").write_bytes(os.urandom(48))
    for app, exe in zip(["tai-albums", "tai-soul"], sys.argv[2:], strict=True):
        folder = root / app
        folder.mkdir()
        client = json.loads(Path(os.environ["MUSIC_CLIENTS"]).read_bytes())[app]
        env = os.environ.copy()
        del env["MUSIC_FETCH_CONFIG"]
        env.update(client["environment"])
        if app == "tai-albums":
            original = Path(env["QBITTORRENT_TEMPLATE"]).read_text()
            assert str(m["ALBUMS"]) in original
            assert "Session\\DHTEnabled=false" in original
            template = folder / "test.ini"
            template.write_text(original.replace(str(m["ALBUMS"]), str(folder)))
            env["QBITTORRENT_TEMPLATE"] = str(template)
        else:
            assert env["SLSKD_SLSK_LISTEN_PORT"] == "15300"
            assert env["SLSKD_DOWNLOADS_DIR"] == str(m["SONGS"])
            for field in ("SLSKD_DOWNLOADS_DIR", "SLSKD_INCOMPLETE_DIR"):
                env[field] = env[field].replace(str(m["SONGS"].parent), str(folder))
        proc = subprocess.Popen([env["MUSIC_COMMAND"], app, exe, *client["arguments"]],
                                env=env, cwd=folder, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            for i in range(120):
                assert proc.poll() is None, (app, proc.returncode)
                try:
                    if app == "tai-albums":
                        data = {"username": m["CONFIG"]["username"], "password": m["secret"]("qb")}
                        response = m["request"](m["QB"] + "auth/login", data=data,
                                                headers={"Referer": m["QB_ORIGIN"]})
                        assert response.cookies
                        assert m["request"](m["QB"] + "torrents/info").json() == []
                        check_local_torrent(folder)
                    else:
                        assert "isLoggedIn" in m["sl"]("server").json()
                        try:
                            m["sl"]("transfers/downloads/batches", json={"id": "invalid", "files": []})
                        except requests.HTTPError as error:
                            assert error.response.status_code == 400
                        else:
                            raise AssertionError("invalid batch accepted")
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

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    likes = root / "likes.csv"
    track = dict(single, id="42")
    with likes.open("w", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=track)
        writer.writeheader()
        writer.writerow(track)
    submitted = []
    observed = []

    def queue(path, **kw):
        if path == "server":
            return SimpleNamespace(json=lambda: {"isLoggedIn": True})
        if path == "transfers/downloads/batches":
            payload = kw["json"]
            assert payload["files"] == [{"filename": item["filename"], "size": item["size"]}]
            assert payload["username"] == "peer"
            submitted.append(payload["id"])
            if len(submitted) == 1:
                return SimpleNamespace(status_code=200, json=lambda: {"failures": [{"filename": item["filename"]}]})
            raise m["requests"].Timeout
        if path.startswith("transfers/"):
            assert path == "transfers/downloads/batches/" + submitted[-1]
            return SimpleNamespace(json=lambda: {"id": submitted[-1], "transfers": observed})
        return cached(path, **kw)

    def state():
        return json.loads((root / "ledger.json").read_text())

    def status():
        return json.loads((root / "status.json").read_text())

    with patch.dict(m["worker"].__globals__, STATE=root, LIKES=likes, MEDIA=root, ALBUMS=root, SONGS=root,
                    inventory=lambda: ({}, set()), indexers=lambda: [], sl=queue,
                    request=lambda *args, **kw: SimpleNamespace(json=lambda: [], cookies=True),
                    secret=lambda label: "fixture"), patch("shutil.disk_usage", return_value=SimpleNamespace(free=300 * gib)):
        m["worker"]()
        assert status()["song"] == 0 and state()["tried"] == {"song:42": "rejected"}
        (root / "ledger.json").unlink()
        m["worker"]()
        assert status()["unconfirmed"] == 1 and state()["tried"] == {"song:42": "reserved"}
        assert "peer" not in json.dumps(state())
        m["worker"]()
        assert status()["unconfirmed"] == 1
        observed.append({"id": "accepted"})
        m["worker"]()
        assert status()["unconfirmed"] == 0 and state()["tried"] == {"song:42": "submitted"}
        assert state()["jobs"][0]["reference"] == submitted[-1] and len(submitted) == 2
        with patch.dict(m["LIMIT"], album=0), patch.dict(m["worker"].__globals__, request=lambda *a, **k: sys.exit("qBittorrent disabled")):
            m["worker"]()
            assert "torrents" not in status()
            assert m["plan"](rows, {}, set())["song"] == [[r] for r in rows]
        with patch.dict(m["LIMIT"], song=0), patch.dict(m["worker"].__globals__, sl=lambda *a, **k: sys.exit("Soulseek disabled")):
            m["worker"]()
            assert status()["torrents"] == 0 and "song_error" not in status()

    waiting = {"tried": {}, "jobs": []}
    assert m["reserve"](waiting["jobs"], "album", [track], gib, 120 * gib, "f" * 40)
    m["reconcile"](waiting, [{"hash": "e" * 40}])
    assert waiting["jobs"][0]["status"] == "reserved"
    m["reconcile"](waiting, [{"hash": "f" * 40}])
    assert waiting["jobs"][0]["status"] == "submitted" and waiting["tried"] == {"album:42": "submitted"}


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
    with patch.dict(m["CONFIG"], indexers=["Other", "RuTracker"]):
        assert m["indexers"]() == [7, 1]
    stats = {}
    assert m["torrent"](rows, [8, 3, 1], stats) is None
    assert stats == {"index_8": 200, "index_3": 429, "index_1": 429}
    try:
        m["torrent"](rows, [1], {})
    except m["Unavailable"]:
        pass
    else:
        raise AssertionError


def offline_queue(url, **kw):
    if url == m["QB"] + "auth/login":
        return SimpleNamespace(cookies=True)
    assert url == m["QB"] + "torrents/info"
    return SimpleNamespace(json=lambda: [
        dict(hash="a" * 40, progress=1, amount_left=0, state="stalledUP", tracker="private-marker"),
        dict(hash="b" * 40, progress=1, amount_left=0, state="checkingResumeData"),
        dict(hash="c" * 40, progress=0.25, amount_left=60, state="stalledDL", num_seeds=0),
        dict(hash="d" * 40, progress=0, amount_left=70, state="queuedDL"),
        dict(hash="e" * 40, progress=1, amount_left=1, state="downloading", num_seeds=2, dlspeed=7),
    ])


def unavailable():
    raise m["Unavailable"]


with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    likes = root / "likes.csv"
    with likes.open("w", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0].keys())
        writer.writeheader()
        writer.writerows(rows + [single])
    queued = [dict(kind="album", rows=rows, bytes=123), dict(kind="song", rows=[single], bytes=456)]
    (root / "ledger.json").write_text(json.dumps({"jobs": queued, "tried": {}}))
    albums = root / "likes" / "albums"
    songs = root / "likes" / "songs"
    for digest in ("a", "b", "e"):
        folder = albums / (digest * 40)
        folder.mkdir(parents=True)
        (folder / f"{digest}.flac").touch()
    (songs / "done").mkdir(parents=True)
    for name in ("tagless", "mismatch", "long"):
        (songs / "done" / f"{name}.flac").touch()
    tags = {
        "a": (["Елка"], "песня0", 179, "Альбом"), "b": (["елка"], "песня1", 180, ""), "e": (["елка"], "песня2", 180, ""),
        "tagless": None, "mismatch": (["private-marker"], "другое", 181, ""), "long": (["other"], "песня0", 220, ""),
    }
    published = []

    def capture(path, row):
        published.append(path.stem)
        return "published"

    with patch.dict(m["worker"].__globals__, STATE=root, LIKES=likes, MEDIA=root, ALBUMS=albums, SONGS=songs / "done",
                    inventory=lambda: ({}, set()), indexers=unavailable, request=offline_queue,
                    secret=lambda label: "fixture", sl=lambda endpoint: SimpleNamespace(json=lambda: {"isLoggedIn": True}),
                    info=lambda path: tags[path.stem], publish=capture):
        m["worker"]()
    assert published == ["a"], published
    status = json.loads((root / "status.json").read_text())
    assert status["album_error"] == "Unavailable"
    assert status["available"] == status["completed"] == 1
    assert status["torrents"] == 5
    assert status["album_states"] == {"ready": 1, "checking": 1, "stalled": 1, "queued": 1, "downloading": 1}
    assert (status["bytes_left"], status["connected_seeds"], status["download_bps"]) == (131, 2, 7)
    assert status["files"]["song"] == {"untagged": 1, "unmatched": 1, "duration_mismatch": 1}
    assert status["files"]["album"] == {"published": 1}
    assert "private-marker" not in json.dumps(status)
    assert json.loads((root / "ledger.json").read_text())["jobs"] == queued
    old = time.time() - 9 * 3600
    os.utime(likes, (old, old))
    for reason in ["stale", "FileNotFoundError"]:
        published.clear()
        with patch.dict(m["worker"].__globals__, STATE=root, LIKES=likes, MEDIA=root, ALBUMS=albums, SONGS=songs / "done",
                        inventory=lambda: ({}, set()), request=offline_queue, secret=lambda label: "fixture",
                        info=lambda path: tags[path.stem], publish=capture,
                        indexers=lambda: sys.exit("unexpected search")):
            assert m["worker"]() == "Unusable likes export: " + reason
        assert published == ["a"]
        assert json.loads((root / "status.json").read_text())["likes_error"] == reason
        likes.unlink(missing_ok=True)

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    source = root / "song.flac"
    subprocess.run(["flac", "--silent", "--force-raw-format", "--endian=little", "--sign=signed",
                    "--channels=1", "--bps=16", "--sample-rate=44100", "--tag=ARTIST=Other",
                    "--tag=TITLE=Sample", "-o", source, "-"], input=os.urandom(88200), check=True)
    data = source.read_bytes()
    source.write_bytes(data[:len(data) // 2])

    def clone(dst, operation, src):
        import fcntl
        assert operation == fcntl.FICLONE
        dst.write(os.read(src, len(data)))
        return 0

    row = dict(single, id="42:7", title="Sample", seconds="1")
    target = root / "published"
    target.mkdir()
    wanted = m["pending"]([{"rows": [row]}])
    with patch.dict(m["publish"].__globals__, TARGET=target, MEDIA=root, RESERVE=0), patch("fcntl.ioctl", clone):
        assert m["info"](source)
        assert m["import_track"](source, wanted, {}) == "invalid_flac"
        assert not list(target.rglob("*.flac"))
        source.write_bytes(data)
        assert m["import_track"](source, wanted, {}) == "published"
        result, = target.rglob("*.flac")
        assert result.read_bytes() == data and result.stat().st_ino != source.stat().st_ino
        with patch.dict(m["inventory"].__globals__, MUSIC=target, STATE=root):
            tracks, _ = m["inventory"]()
            assert m["present"](tracks, row)
            assert m["import_track"](source, wanted, tracks) == "existing"
            with patch("sanctum_music.likes.info", side_effect=AssertionError):
                assert m["inventory"]()[0] == tracks

stats = {}
assert not m["completed_albums"]([
    dict(hash="../outside", state="stalledUP", progress=1, amount_left=0),
    dict(hash="c" * 40, state="uploading", progress=1, amount_left=4),
    dict(hash="d" * 40, state="missingFiles", progress=1, amount_left=0),
    dict(hash="e" * 40, state="private-marker", progress=1, amount_left=0),
], stats)
assert stats["album_states"] == {"invalid": 1, "inconsistent": 1, "error": 1, "other": 1}
assert "private-marker" not in json.dumps(stats)

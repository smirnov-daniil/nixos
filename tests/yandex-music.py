import csv
import runpy
import sys
import tempfile
from pathlib import Path
from types import SimpleNamespace as Record
from unittest.mock import patch

from yandex_music import TrackShort

sync = runpy.run_module(sys.argv[1])
index = {("елка", "трек"): [("альбом", 180, "А/Б.flac"), ("сборник", 181, "В.flac")]}
assert sync["match"](index, ["Ёлка"], "Трек", "", 180) == ("ambiguous", "")
assert sync["match"](index, ["Ёлка"], "Трек", "", 190) == ("missing", "")


class Client:
    account_uid = 124
    likes = [TrackShort(id=i, album_id=42, timestamp="2026-01-01") for i in [3, 2, 1]]

    def users_likes_tracks(self):
        return Record(tracks=self.likes)

    def tracks(self, ids):
        assert ids == ["3:42", "2:42", "1:42"]
        return [Record(id=i, real_id=None, artists=[Record(name="Ёлка")], title=title,
                       albums=[Record(id=42, title="Альбом")], version=None, duration_ms=180000)
                for i, title in [(1, "=test"), (3, "Трек")]]


with tempfile.TemporaryDirectory() as tmp:
    state = Path(tmp)
    playlists = state / "Playlists"
    playlists.mkdir()
    client = Client()
    sync["export"](client, index, state, playlists)
    playlist, = playlists.glob("*.m3u")
    assert playlist.read_text().splitlines() == ["#EXTM3U", "../А/Б.flac"]
    with (state / "likes.csv").open(encoding="utf-8-sig") as file:
        rows = list(csv.DictReader(file))
    assert [r["status"] for r in rows] == ["matched", "unavailable", "missing"]
    assert rows[-1]["title"] == "'=test"
    assert rows[-1]["artists"] == '["Ёлка"]'
    before = (state / "likes.csv").read_bytes()
    files = [playlist, state / "likes.csv", state / "missing.csv", state / "albums.csv", state / "status.json", state / "account"]
    snapshot = [file.read_bytes() for file in files]
    client.account_uid = 456
    try:
        sync["export"](client, index, state, playlists)
    except SystemExit as error:
        assert "account differs" in str(error)
    else:
        raise AssertionError
    client.device_auth = lambda **kwargs: Record(access_token="test-only")
    client.init = lambda: None
    with patch.dict(sync["login"].__globals__, Client=lambda: client), patch("subprocess.run") as encrypt:
        try:
            sync["login"](state / "unused", "unused", "fixture", state)
        except SystemExit as error:
            assert "account differs" in str(error)
        else:
            raise AssertionError
        encrypt.assert_not_called()
    client.account_uid = 124
    try:
        sync["export"](client, {}, state, playlists)
    except RuntimeError:
        pass
    else:
        raise AssertionError
    assert [file.read_bytes() for file in files] == snapshot
    original = Path.replace

    def interrupt(src, dst):
        if src.name == "likes.csv":
            raise OSError("test interrupted export")
        return original(src, dst)

    with patch.object(Path, "replace", interrupt):
        try:
            sync["export"](client, {("елка", "трек"): [("альбом", 180, "В.flac")]}, state, playlists)
        except OSError:
            pass
        else:
            raise AssertionError
    assert [file.read_bytes() for file in files] == snapshot
    client.likes = []
    try:
        sync["export"](client, index, state, playlists)
    except RuntimeError:
        pass
    else:
        raise AssertionError
    assert (state / "likes.csv").read_bytes() == before

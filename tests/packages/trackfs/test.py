import io
import os
import subprocess
from pathlib import Path

from mutagen.flac import FLAC
from view import Music

library = Path("music")
downloads = Path("downloads")
library.mkdir()
downloads.mkdir()
pcm = bytes(range(256)) * 1176
album = downloads / 'disc $(touch unsafe).flac'
subprocess.run(["flac", "-s", "--force-raw-format", "--endian=little", "--channels=1",
                "--bps=16", "--sample-rate=44100", "--sign=signed", "-o", album, "-"],
               input=pcm, check=True)
original = album.read_bytes()
cue = album.with_suffix(".cue")
text = """PERFORMER "Artist"
TITLE "Альбом"
FILE "disc.wav" WAVE
  TRACK 01 AUDIO
    TITLE "Начало"
    INDEX 01 00:00:00
  TRACK 02 AUDIO
    TITLE "End"
    INDEX 00 00:01:00
    INDEX 01 00:01:01
"""
view = Music(library, downloads)
root = "/CUE Albums"
assert not view.entries(root)
cue.write_bytes(text.encode("cp1251"))
(downloads / "plain.flac").write_bytes(original)
(downloads / "private.txt").write_text("private")
(downloads / "link").symlink_to(library.resolve())
(library / "normal.flac").hardlink_to(downloads / "plain.flac")
names = sorted(view.entries(root))
assert names == ["01 - Начало.flac", "02 - End.flac"], names
decoded = b""
for i, name in enumerate(names):
    path = root + "/" + name
    size = view.getattr(path)["st_size"]
    fd = view.open(path, os.O_RDONLY)
    data = view.read(path, size + 100, 0, fd)
    assert len(data) == size and view.read(path, 64, size-64, fd) == data[-64:]
    view.release(path, fd)
    audio = FLAC(io.BytesIO(data))
    assert audio["album"] == ["Альбом"] and audio["tracknumber"] == [str(i + 1)]
    assert audio["artist"] == ["Artist"]
    if i == 0:
        assert audio.info.total_samples == 44100 + 588
    decoded += subprocess.run(["flac", "-s", "-d", "-c", "--force-raw-format", "--endian=little",
                               "--sign=signed", "-"], input=data, capture_output=True, check=True).stdout
assert decoded == pcm and original == album.read_bytes() and not Path("unsafe").exists()
fd = view.open("/normal.flac", os.O_RDONLY)
assert os.fstat(fd).st_ino == (downloads / "plain.flac").stat().st_ino
view.release("/normal.flac", fd)
try:
    view.open("/normal.flac", os.O_WRONLY)
    raise AssertionError
except OSError:
    pass
cue.write_text(text.replace("00:01:01", "00:00:00"))
assert not view.entries(root)
cue.write_text(text)
embedded = library / "embedded.flac"
embedded.write_bytes(original)
audio = FLAC(embedded)
audio["cuesheet"] = text
audio.save()
assert set(view.entries("/")) == {*names, "normal.flac", "CUE Albums"}
(library / "linked-image.flac").hardlink_to(album)
assert "linked-image.flac" not in view.entries("/")
assert sorted(view.entries(root)) == names
native = library / "native"
native.mkdir()
disc = native / "disc.flac"
disc.write_bytes(original)
subprocess.run(["metaflac", f"--import-cuesheet-from={cue}", disc], check=True)
first = "/native/01 - Track 01.flac"
fd = view.open(first, os.O_RDONLY)
audio = FLAC(io.BytesIO(view.read(first, view.getattr(first)["st_size"], 0, fd)))
view.release(first, fd)
assert audio.info.total_samples == 44688 and audio.cuesheet is None
wv = downloads / "wavpack"
wv.mkdir()
subprocess.run(["ffmpeg", "-v", "error", "-i", album, "-c:a", "wavpack", wv / "disc.wv"], check=True)
(wv / "disc.wv.cue").write_text(text)
decoded = b""
for name in names:
    path = root + "/wavpack/" + name
    fd = view.open(path, os.O_RDONLY)
    data = view.read(path, view.getattr(path)["st_size"], 0, fd)
    view.release(path, fd)
    decoded += subprocess.run(["flac", "-s", "-d", "-c", "--force-raw-format", "--endian=little",
                               "--sign=signed", "-"], input=data, capture_output=True, check=True).stdout
assert decoded == pcm

import catalog
import json
from mutagen.flac import Picture

manual = library / "Artist" / "Album"
manual.mkdir(parents=True)
catalogs = Path("catalogs")
catalogs.mkdir()
expected = {}
for i, name in enumerate(names):
    path = root + "/wavpack/" + name
    fd = view.open(path, os.O_RDONLY)
    target = manual / f"{i+1:02} Original.flac"
    target.write_bytes(view.read(path, view.getattr(path)["st_size"], 0, fd))
    view.release(path, fd)
    audio = FLAC(target)
    audio["musicbrainz_trackid"] = str(i)
    picture = Picture()
    picture.mime = "image/png"
    picture.data = b"cover"
    audio.add_picture(picture)
    audio.save()
    expected[target.name] = catalog.snapshot(audio)
record = catalog.prepare(library.resolve(), downloads.resolve(), Path("Artist/Album"), Path("wavpack/disc.wv"))
assert len(record["artwork"]) == 1
(catalogs / "album.json").write_text(json.dumps(record))
manual.rename(library / "previous")
manual.mkdir()
mapped = Music(library, downloads, catalogs.resolve())
assert not mapped.entries(root + "/wavpack")
for name, metadata in expected.items():
    path = "/Artist/Album/" + name
    fd = mapped.open(path, os.O_RDONLY)
    audio = FLAC(io.BytesIO(mapped.read(path, mapped.getattr(path)["st_size"], 0, fd)))
    mapped.release(path, fd)
    assert catalog.snapshot(audio) == metadata

layout = {"folder": "Images", "mappedAlbums": ["Artist/Album"]}
(library / "Images").mkdir()
(catalogs / "a.json").write_text("{")
(catalogs / "broken.json").write_text(json.dumps(dict(record, album="Artist/Missing")))
(catalogs / "extra.json").write_text(json.dumps(dict(record, tracks=record["tracks"] + record["tracks"][1:])))
(catalogs / "album.json").rename(catalogs / "album.disabled")
partial = Music(library, downloads, catalogs, layout)
assert not partial.albums and sorted(partial.entries("/Images/wavpack")) == names
(catalogs / "album.disabled").rename(catalogs / "z.json")
partial = Music(library, downloads, catalogs, layout)
assert set(partial.entries("/Artist/Album")) == set(expected)
assert not partial.entries("/Images/wavpack") and "Images" in partial.entries("/")
assert not Music(library, downloads, catalogs, dict(layout, mappedAlbums=[])).albums
(library / "Images/private.txt").touch()
try:
    Music(library, downloads, catalogs, layout)
    raise AssertionError
except ValueError:
    pass
(catalogs / "z.json").rename(catalogs / "album.json")
(catalogs / "manual.json").write_text(json.dumps({"wavpack": "previous"}))
(catalogs / "album.json").rename(catalogs / "album.disabled")
manual_view = Music(library, downloads, catalogs)
assert not manual_view.entries(root + "/wavpack")
assert set(manual_view.entries("/previous")) == set(expected)
(library / "previous").rename(library / "moved")
assert sorted(manual_view.entries(root + "/wavpack")) == names

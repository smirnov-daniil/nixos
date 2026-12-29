import argparse
import errno
import json
import logging
import os
import re
import stat
import subprocess
import tempfile
import time
from dataclasses import dataclass, replace
from functools import lru_cache
from pathlib import Path

import catalog
import cuesheet
from lark.exceptions import LarkError
from mfusepy import FUSE, FuseOSError, Operations
from mutagen.flac import FLAC, error as FlacError


FORMATS = {".ape": "ape", ".wv": "wv", ".flac": "flac"}


@dataclass(frozen=True)
class Source:
    path: Path
    version: tuple
    cue: Path | None = None
    cue_version: tuple = ()
    metadata: Path | None = None
    metadata_version: tuple = ()


def version(info):
    return info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns


def reader(path, expected):
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, "rb") as stream:
        if version(os.fstat(fd)) != expected or path.resolve() != path:
            raise FuseOSError(errno.ESTALE)
        return os.fdopen(os.dup(fd), "rb")


@lru_cache(maxsize=4096)
def tracks(source):
    try:
        with reader(source.path, source.version) as stream:
            fmt = FORMATS[source.path.suffix.lower()]
            if fmt == "flac":
                audio = FLAC(stream)
                rate, total = audio.info.sample_rate, audio.info.total_samples
                text = audio.get("cuesheet", [""])[0]
            else:
                if not source.cue:
                    return []
                fd = stream.fileno()
                raw = subprocess.check_output(["ffprobe", "-v", "error", "-f", fmt, "-select_streams", "a:0",
                                               "-show_entries", "stream=sample_rate,time_base,duration_ts,bits_per_raw_sample",
                                               "-of", "json", f"/proc/self/fd/{fd}"], pass_fds=(fd,))
                info = json.loads(raw)["streams"][0]
                rate, total = int(info["sample_rate"]), int(info["duration_ts"])
                if info["time_base"] != f"1/{rate}" or int(info.get("bits_per_raw_sample", 0)) not in (16, 24):
                    return []
                text = ""
        if source.cue:
            with reader(source.cue, source.cue_version) as stream:
                raw = stream.read(1024 * 1024 + 1)
            if len(raw) > 1024 * 1024:
                return []
            try:
                text = raw.decode("utf-8-sig")
            except UnicodeDecodeError:
                text = raw.decode("cp1251")
        if fmt == "flac" and not text and audio.cuesheet:
            rows = []
            for track in audio.cuesheet.tracks[:-1]:
                if track.type:
                    return []
                offset = dict(track.indexes).get(1, 0)
                title = audio.get(f"cue_track{track.track_number:02}_title", [f"Track {track.track_number:02}"])[0]
                rows.append((track.start_offset + offset, dict(title=title, tracknumber=str(track.track_number),
                                                                tracktotal=str(len(audio.cuesheet.tracks) - 1))))
            ends = [start for start, _ in rows[1:]] + [audio.info.total_samples]
            if 2 <= len(rows) <= 99 and all(start < end for (start, _), end in zip(rows, ends)):
                return [(start, end, tags) for (start, tags), end in zip(rows, ends)]
            return []
        if not text or len(text) > 1024 * 1024 or len(re.findall(r"^\s*FILE\s", text, re.M | re.I)) > 1:
            return []
        sheet = cuesheet.parse(text.strip() + "\n", total / rate)
        if not 2 <= len(sheet.tracks) <= 99:
            return []
        starts = []
        for track in sheet.tracks:
            t = track.start
            if track.type != "AUDIO" or not t or t.ss >= 60 or t.ff >= 75:
                return []
            starts.append(((60 * t.mm + t.ss) * 75 + t.ff) * rate // 75)
        starts.append(total)
        if any(a >= b for a, b in zip(starts, starts[1:])):
            return []
        result = []
        for i, track in enumerate(sheet.tracks):
            tags = dict(title=track.title or f"Track {track.num:02}", tracknumber=str(track.num),
                        tracktotal=str(len(sheet.tracks)), album=sheet.album,
                        albumartist=sheet.albumartists, artist=track.artists or sheet.albumartists,
                        date=sheet.year, discnumber=sheet.discnumber)
            result.append((starts[i], starts[i + 1], tags))
        return result
    except (OSError, FlacError, ValueError, AttributeError, IndexError, LarkError, TypeError, KeyError, subprocess.CalledProcessError):
        logging.warning("Invalid album %s", source.path)
        return []


def unique_fields(pairs):
    fields = dict(pairs)
    if len(fields) != len(pairs):
        raise ValueError("Duplicate JSON key")
    return fields


@lru_cache(maxsize=64)
def record(path, stamp):
    with reader(path, stamp) as stream:
        return json.load(stream, object_pairs_hook=unique_fields)


@lru_cache(maxsize=2)
def render(source, index):
    start, end, tags = tracks(source)[index]
    with tempfile.TemporaryDirectory() as work, reader(source.path, source.version) as stream:
        target = Path(work) / "track.flac"
        fd = stream.fileno()
        fmt = FORMATS[source.path.suffix.lower()]
        if fmt == "flac":
            command = ["flac", "-s", "-0", f"--skip={start}", f"--until={end}", "-o", target, f"/proc/self/fd/{fd}"]
        else:
            command = ["ffmpeg", "-nostdin", "-v", "error", "-xerror", "-f", fmt, "-i", f"/proc/self/fd/{fd}",
                       "-map", "0:a:0", "-af", f"atrim=start_sample={start}:end_sample={end}",
                       "-map_metadata", "-1", "-c:a", "flac", "-compression_level", "0", target]
        subprocess.run(command, pass_fds=(fd,), check=True)
        audio = FLAC(target)
        if audio.info.total_samples != end - start:
            raise FuseOSError(errno.EIO)
        audio.metadata_blocks[:] = [b for b in audio.metadata_blocks if b.code not in (3, 5)]
        for key in list(audio.keys()):
            if key.lower() in ("cuesheet", "musicbrainz_trackid", "musicbrainz_releasetrackid") or key.lower().startswith("cue_track"):
                del audio[key]
        for key, value in tags.items():
            if value:
                audio[key] = value
        if source.metadata:
            data = record(source.metadata, source.metadata_version)
            row = data["tracks"][index]
            catalog.restore(audio, dict(row, pictures=[data["artwork"][key] for key in row["pictures"]]))
        audio.save()
        return target.open("rb")


@lru_cache(maxsize=65536)
def size(source, index):
    return os.fstat(render(source, index).fileno()).st_size


class Music(Operations):
    use_ns = True

    def __init__(self, library, downloads, catalogs=None, folder=catalog.DEFAULT_FOLDER):
        self.library = library.resolve(strict=True)
        self.downloads = downloads.resolve(strict=True)
        self.folder = folder
        reserved = self.library / self.folder
        if not self.folder or self.folder in (".", "..") or Path(self.folder).name != self.folder:
            raise ValueError("Invalid CUE folder name")
        if reserved.is_symlink() or (reserved.exists() and (not reserved.is_dir() or any(reserved.iterdir()))):
            raise ValueError("CUE folder name already in use")
        self.albums = {}
        self.mapped = set()
        self.manual = {}
        self.complete = True
        if catalogs:
            try:
                if catalogs.is_symlink():
                    raise ValueError("Invalid catalog directory")
                paths = [p for p in catalogs.absolute().iterdir() if p.suffix == ".json" and not p.name.startswith(".")]
            except (OSError, ValueError) as error:
                logging.warning("Cannot list %s: %s", catalogs, error)
                self.complete = False
                return
            for path in sorted(paths, key=lambda p: (p.name != "manual.json", p)):
                try:
                    if path.name == "manual.json":
                        self.load_manual(path)
                    else:
                        self.load_album(path)
                except (OSError, ValueError, TypeError, KeyError, AttributeError, FlacError) as error:
                    self.complete = False
                    logging.warning("Ignoring %s: %s", path, error)

    def manifest(self):
        return dict(complete=self.complete, folder=self.folder,
                    albums=[str(p.relative_to(self.library)) for p in self.albums])

    def load_manual(self, path):
        entries = record(path, version(path.lstat()))
        for release, album in entries.items():
            path = Path(album)
            if (not release or release == ".." or Path(release).name != release or "\0" in release
                    or not path.parts or path.is_absolute() or ".." in path.parts or path.parts[0] == self.folder
                    or (self.library / path).resolve() != self.library / path):
                raise ValueError("Invalid manual album path")
        self.manual = {release: self.library / album for release, album in entries.items()}

    def load_album(self, path):
        stamp = version(path.lstat())
        data = record(path, stamp)
        album, image = Path(data["album"]), Path(data["image"])
        if image.is_absolute() or ".." in image.parts or len(image.parts) < 2:
            raise ValueError("Invalid catalog path")
        catalog.validate_album(album, self.folder)
        folder = self.library / album
        if folder.resolve() != folder or not folder.is_dir() or folder in self.albums:
            raise ValueError("Missing or duplicate album folder")
        items = self.entries("/" + self.folder + "/" + str(image.parent))
        sources = {s for s, i in items.values() if i is not None and s.path == self.downloads / image}
        if len(sources) != 1:
            raise ValueError("Missing or duplicate catalog image")
        source = replace(sources.pop(), metadata=path, metadata_version=stamp)
        rows = data["tracks"]
        names = [row["name"] for row in rows]
        if not names or len(set(names)) != len(names) or len(names) != len(tracks(source)) or any(
                Path(n).name != n or "\0" in n or len(os.fsencode(n)) > 255 or not n.lower().endswith(".flac") for n in names):
            raise ValueError("Invalid catalog tracks")
        catalog.validate_tracks(data, tracks(source))
        self.albums[folder] = {n: (source, i) for i, n in enumerate(names)}
        self.mapped.add(source.path)

    def directory(self, path):
        parts = Path(path).parts[1:]
        downloaded = parts[:1] == (self.folder,)
        root = self.downloads if downloaded else self.library
        folder = root.joinpath(*(parts[1:] if downloaded else parts))
        if ".." in parts or folder.resolve() != folder:
            raise FuseOSError(errno.ENOENT)
        return folder, downloaded

    @lru_cache(maxsize=1)
    def linked_images(self, minute):
        images = set()
        for folder, dirs, names in self.downloads.walk():
            dirs[:] = [name for name in dirs if not name.startswith(".")]
            if any(Path(name).suffix.lower() in FORMATS for name in names):
                path = Path("/") / self.folder / folder.relative_to(self.downloads)
                try:
                    entries = self.entries(str(path))
                except OSError:
                    continue
                for src, index in entries.values():
                    if index == 0:
                        images.add(src.version[:2])
        return images

    def entries(self, path):
        folder, downloaded = self.directory(path)
        files = {}
        linked = set()
        if downloaded:
            album = self.manual.get(folder.relative_to(self.downloads).parts[0]) if folder != self.downloads else None
            if album and album.resolve() == album and any(album.glob("*.flac")):
                return {}
        result = {}
        if path == "/":
            result[self.folder] = (Source(self.downloads, version(self.downloads.stat())), None)
        with os.scandir(folder) as listing:
            for entry in listing:
                if entry.name.startswith("."):
                    continue
                try:
                    info = entry.stat(follow_symlinks=False)
                except FileNotFoundError:
                    continue
                src = Source(Path(entry.path), version(info))
                if path == "/" and entry.name == self.folder:
                    continue
                if stat.S_ISDIR(info.st_mode):
                    result[entry.name] = (src, None)
                elif stat.S_ISREG(info.st_mode):
                    files[entry.name] = src
                    if not downloaded and info.st_nlink > 1 and src.path.suffix.lower() in FORMATS:
                        linked.add(src.version[:2])
        cues = {name.lower(): src for name, src in files.items() if name.lower().endswith(".cue")}
        albums = {}
        for name, src in files.items():
            ext = src.path.suffix.lower()
            if downloaded and src.path in self.mapped:
                continue
            if ext in FORMATS:
                if src.version[:2] in linked and src.version[:2] in self.linked_images(int(time.monotonic() // 60)):
                    continue
                cue = cues.get(name.lower() + ".cue") or cues.get(src.path.stem.lower() + ".cue")
                if cue:
                    src = Source(src.path, src.version, cue.path, cue.version)
                if tracks(src):
                    albums[name] = src
                    continue
            if not downloaded and ext != ".cue":
                result[name] = (src, None)
        if downloaded and albums:
            for name, src in files.items():
                if src.path.suffix.lower() in (".jpg", ".jpeg", ".png", ".webp"):
                    result[name] = (src, None)
        for name, src in sorted(albums.items()):
            for i, (_, _, tags) in enumerate(tracks(src)):
                title = re.sub(r'[\x00-\x1f/\\]', "_", tags["title"])
                prefix = f"{i+1:02} - "
                label = prefix + title.encode()[:208].decode(errors="ignore")
                candidate = label + ".flac"
                n = 1
                while candidate in result:
                    n += 1
                    candidate = f"{label} ({n}).flac"
                result[candidate] = (src, i)
        result.update(self.albums.get(folder, {}))
        return result

    @lru_cache(maxsize=32)
    def listing(self, path, stamp, second):
        return self.entries(path)

    def lookup(self, path):
        if path == "/":
            return Source(self.library, version(self.library.stat())), None
        try:
            parent, name = os.path.split(path)
            folder, _ = self.directory(parent)
            return self.listing(parent, folder.stat().st_mtime_ns, int(time.monotonic()))[name]
        except KeyError:
            raise FuseOSError(errno.ENOENT)

    def readdir(self, path, fh):
        return [".", "..", *self.entries(path)]

    def getattr(self, path, fh=None):
        src, index = self.lookup(path)
        info = src.path.lstat()
        directory = stat.S_ISDIR(info.st_mode)
        mtime = max(info.st_mtime_ns, src.cue_version[3]) if src.cue else info.st_mtime_ns
        length = info.st_size if index is None else size(src, index)
        return dict(st_mode=stat.S_IFDIR | 0o550 if directory else stat.S_IFREG | 0o440,
                    st_size=length,
                    st_blocks=info.st_blocks if index is None else (length + 511) // 512,
                    st_uid=os.getuid(), st_gid=os.getgid(), st_nlink=2 if directory else 1,
                    st_atime=mtime, st_mtime=mtime, st_ctime=mtime)

    def open(self, path, flags):
        if flags & (os.O_ACCMODE | os.O_TRUNC | os.O_CREAT):
            raise FuseOSError(errno.EROFS)
        src, index = self.lookup(path)
        if index is not None:
            return os.dup(render(src, index).fileno())
        with reader(src.path, src.version) as stream:
            return os.dup(stream.fileno())

    def read(self, path, size, offset, fh):
        return os.pread(fh, size, offset)

    def release(self, path, fh):
        os.close(fh)
        return 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("library", type=Path)
    parser.add_argument("downloads", type=Path)
    parser.add_argument("mount")
    parser.add_argument("--catalogs", type=Path)
    parser.add_argument("--folder", default=catalog.DEFAULT_FOLDER)
    parser.add_argument("--manifest", type=Path)
    parser.add_argument("--allow-other", action="store_true")
    args = parser.parse_args()
    if not os.getuid():
        parser.error("run as an unprivileged user")
    music = Music(args.library, args.downloads, args.catalogs, args.folder)
    if args.manifest:
        with args.manifest.open("x") as stream:
            json.dump(music.manifest(), stream)
            os.fchmod(stream.fileno(), 0o640)
    FUSE(music, args.mount, foreground=True, ro=True,
         default_permissions=True, allow_other=args.allow_other, nothreads=True)

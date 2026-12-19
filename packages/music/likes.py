import csv
import hashlib
import json
import logging
import os
import re
import subprocess
import sys
import tempfile
import time
from collections import Counter
from contextlib import ExitStack
from pathlib import Path

import mutagen
from yandex_music import Client


def account(client, state):
    if not client.account_uid:
        raise ValueError("account")
    identity = hashlib.sha256(str(client.account_uid).encode()).digest()
    try:
        fd = os.open(state / "account", os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        return identity
    with os.fdopen(fd, "rb") as marker:
        if marker.read(len(identity) + 1) != identity:
            raise SystemExit("Yandex Music account differs from the last successful export")
    return identity


def login(target, creds, device, state):
    def show(code):
        print(f"Открой {code.verification_url} и введи код {code.user_code}", flush=True)

    client = Client()
    token = client.device_auth(on_code=show, device_name=device)
    client.init()
    account(client, state)
    if not token.access_token:
        raise ValueError("account")
    with tempfile.TemporaryDirectory(dir=target.parent) as tmp:
        encrypted = Path(tmp) / target.name
        subprocess.run([creds, "encrypt", "--with-key=host", "--name=yandex-music", "-", encrypted],
                       input=token.access_token.encode(), check=True)
        encrypted.replace(target)
    print("Вход подтверждён. Начинаю сверку с медиатекой.")


def norm(value):
    return re.sub(r"[\W_]+", "", (value or "").casefold().replace("ё", "е"))


TOLERANCE = 3


def info(path):
    try:
        audio = mutagen.File(path, easy=True)
        if audio and audio.get("title") and audio.get("artist"):
            return audio["artist"], audio["title"][0], audio.info.length, audio.get("album", [""])[0]
    except (mutagen.MutagenError, ValueError):
        pass
    return None


def add(index, artists, title, album, seconds, ref):
    for artist in set(map(norm, artists)):
        if artist and norm(title):
            index.setdefault((artist, norm(title)), []).append((norm(album), seconds, ref))


def library(root, cache=None):
    index = {}
    current = {}

    def fail(error):
        raise error

    for folder, dirs, names in os.walk(root, onerror=fail):
        dirs[:] = [d for d in dirs if not d.startswith(".") and d != "Playlists"]
        for name in names:
            path = Path(folder) / name
            if path.suffix.lower() not in {".mp3", ".flac", ".m4a", ".ogg", ".opus", ".wav", ".wma", ".ape"}:
                continue
            relative = str(path.relative_to(root))
            if path.is_symlink() or not relative.isprintable():
                continue
            if cache is None:
                tags = info(path)
            else:
                st = path.stat()
                stamp = f"{st.st_dev}-{st.st_ino}-{st.st_mtime_ns}-{st.st_size}"
                tags = cache[stamp] if stamp in cache else info(path)
                current[stamp] = tags
            if tags:
                artists, title, seconds, album = tags
                add(index, artists, title, album, seconds, relative)
    if not index:
        raise RuntimeError("empty library")
    if cache is not None:
        cache.clear()
        cache.update(current)
    return index


def match(index, artists, title, album, seconds):
    candidates = set()
    for artist in artists:
        for record in index.get((norm(artist), norm(title)), []):
            if seconds and abs(record[1] - seconds) <= TOLERANCE:
                candidates.add(record)
    exact = [r for r in candidates if norm(album) and r[0] == norm(album)]
    choices = exact or list(candidates)
    if len(choices) == 1:
        return "matched", choices[0][2]
    return ("ambiguous" if choices else "missing"), ""


def rows_for(client, index):
    likes = client.users_likes_tracks().tracks
    if not likes:
        raise RuntimeError("empty response")
    for start in range(0, len(likes), 50):
        batch = likes[start:start + 50]
        tracks = client.tracks([like.track_id for like in batch])
        found = {str(t.id): t for t in tracks if t}
        for track in tracks:
            if track and track.real_id:
                found.setdefault(str(track.real_id), track)
        if not found:
            raise RuntimeError("empty batch")
        for like in batch:
            track = found.get(str(like.id))
            base = [like.track_id, like.timestamp]
            if not track or not track.title:
                yield base + ["", "", "", "", "[]", "unavailable", ""]
                continue
            artists = [a.name for a in track.artists or [] if a.name]
            albums = track.albums or []
            album = next((a for a in albums if str(a.id) == str(like.album_id)), None)
            album = (album or albums[0]).title if albums else ""
            title = track.title + (f" ({track.version})" if track.version else "")
            seconds = (track.duration_ms or 0) / 1000
            status, path = match(index, artists, title, album, seconds)
            yield base + [", ".join(artists), title, album, seconds, json.dumps(artists, ensure_ascii=False), status, path]
        if start + 50 < len(likes):
            time.sleep(0.5)


def safe(value):
    if isinstance(value, str) and value.lstrip().startswith(("=", "+", "-", "@")):
        return "'" + value
    return value


def table(path, header, rows):
    with path.open("w", encoding="utf-8-sig", newline="") as output:
        writer = csv.writer(output)
        writer.writerow(header)
        writer.writerows(map(safe, row) for row in rows)


def replace(src, dest, rollback):
    if dest.is_symlink():
        raise RuntimeError("unexpected symlink")
    if dest.exists():
        previous = src.with_suffix(".previous")
        os.link(dest, previous)
        rollback.callback(previous.replace, dest)
    else:
        rollback.callback(dest.unlink, missing_ok=True)
    src.replace(dest)


def export(client, index, state, playlists):
    identity = account(client, state)
    rows = list(rows_for(client, index))
    paths = [row[-1] for row in rows if row[-1]]
    missing = [row for row in rows if not row[-1]]
    albums = Counter((r[2], r[4]) for r in missing if r[2] and r[4])
    counts = dict(total=len(rows), **Counter(r[-2] for r in rows))
    header = ["id", "liked_at", "artist", "title", "album", "seconds", "artists", "status", "path"]
    playlist = playlists / "Яндекс Музыка — Мне нравится.m3u"
    if not paths and playlist.exists():
        raise RuntimeError("no matches for existing playlist")
    with tempfile.TemporaryDirectory(dir=state) as tmp, ExitStack() as staging, ExitStack() as rollback:
        folder = Path(tmp)
        table(folder / "likes.csv", header, rows)
        table(folder / "missing.csv", header, missing)
        table(folder / "albums.csv", ["artist", "album", "missing"],
              ([*key, count] for key, count in albums.most_common()))
        (folder / "status.json").write_text(json.dumps(counts) + "\n")
        (folder / "account").write_bytes(identity)
        if paths:
            new = Path(staging.enter_context(tempfile.TemporaryDirectory(dir=playlists))) / playlist.name
            new.write_text("#EXTM3U\n" + "".join(f"../{p}\n" for p in paths))
            new.chmod(0o640)
            replace(new, playlist, rollback)
        for name in ["account", "missing.csv", "albums.csv", "status.json", "likes.csv"]:
            replace(folder / name, state / name, rollback)
        rollback.pop_all()
    print(json.dumps(counts))


def main():
    logging.disable(logging.CRITICAL)
    if sys.argv[1] == "login":
        login(Path(sys.argv[2]), sys.argv[3], sys.argv[4], Path(sys.argv[5]))
    elif sys.argv[1] == "sync":
        token = (Path(os.environ["CREDENTIALS_DIRECTORY"]) / "yandex-music").read_text().strip()
        client = Client(token).init()
        export(client, library(Path(sys.argv[3])), Path(os.environ["STATE_DIRECTORY"]), Path(sys.argv[2]))


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        sys.exit(f"Yandex Music {sys.argv[1]} failed ({type(error).__name__})")

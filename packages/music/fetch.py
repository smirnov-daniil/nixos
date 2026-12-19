import base64
import csv
import fcntl
import hashlib
import hmac
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import uuid
import xml.etree.ElementTree as ET
from collections import Counter, defaultdict
from pathlib import Path, PureWindowsPath
from urllib.parse import urlsplit

import fastbencode
import requests

from .likes import TOLERANCE, add, info, library, match, norm

CONFIG = json.loads(Path(os.environ["MUSIC_FETCH_CONFIG"]).read_bytes())
MEDIA = Path(CONFIG["mediaDir"])
MUSIC = Path(CONFIG["library"])
TARGET = Path(CONFIG["yandexTarget"])
ALBUMS = Path(CONFIG["downloaderPaths"]["tai-albums"])
SONGS = Path(CONFIG["downloaderPaths"]["tai-soul"])
STATE = Path(CONFIG["state"])
LIKES = Path(CONFIG["likesFile"])
GIB = 1024 ** 3
LIMIT = CONFIG["limits"]
RESERVE = CONFIG["reserveGiB"] * GIB
QB_ORIGIN = f"http://127.0.0.1:{CONFIG['qbittorrentPort']}/"
QB = QB_ORIGIN + "api/v2/"
SL = f"http://127.0.0.1:{CONFIG['soulseekPort']}/api/v0/"
PROW = f"http://127.0.0.1:{CONFIG['prowlarrPort']}"
LOCAL = requests.Session()
LOCAL.trust_env = False


def credential(name):
    return Path(os.environ["CREDENTIALS_DIRECTORY"]) / name


def secret(label):
    return hmac.digest(credential("music-fetch").read_bytes(), label.encode(), "sha256").hex()


def header(app):
    key = ET.parse(credential(app + ".xml")).findtext("ApiKey")
    if not key:
        raise ValueError("api")
    return {"X-Api-Key": key}


def write(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, mode="w", delete=False) as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())
    os.replace(f.name, path)


def daemon(name, binary):
    home = Path.cwd()
    os.environ["HOME"] = str(home)
    if name == "tai-soul":
        for part in ("partial", "done"):
            (SONGS / part).mkdir(mode=0o750, exist_ok=True)
        os.environ.update(
            SLSKD_SLSK_USERNAME="tl" + secret("id")[:14],
            SLSKD_SLSK_PASSWORD=secret("soul")[:28],
            SLSKD_USERNAME="local", SLSKD_PASSWORD=secret("web"),
            SLSKD_API_KEY=secret("api"), SLSKD_HTTP_IP_ADDRESS="127.0.0.1",
            SLSKD_HTTP_PORT=str(CONFIG["soulseekPort"]), SLSKD_NO_HTTPS="true",
            SLSKD_SLSK_LISTEN_IP_ADDRESS="127.0.0.1", SLSKD_SLSK_LISTEN_PORT=str(CONFIG["soulseekPeerPort"]),
            SLSKD_DOWNLOADS_DIR=str(SONGS / "done"),
            SLSKD_INCOMPLETE_DIR=str(SONGS / "partial"),
            SLSKD_NO_VERSION_CHECK="true", SLSKD_NO_DISK_LOGGER="true",
        )
        os.execl(binary, binary, "--app-dir", str(home))
    config = home / "qBittorrent/config/qBittorrent.conf"
    config.parent.mkdir(parents=True, exist_ok=True)
    salt = os.urandom(16)
    hashed = hashlib.pbkdf2_hmac("sha512", secret("qb").encode(), salt, 100000)
    value = ":".join(base64.b64encode(b).decode() for b in (salt, hashed))
    write(config, rf"""[Preferences]
WebUI\Address=127.0.0.1
WebUI\Username=local
WebUI\Password_PBKDF2="@ByteArray({value})"
WebUI\LocalHostAuth=true
WebUI\UPnP=false
[Network]
PortForwardingEnabled=false
[BitTorrent]
Session\DefaultSavePath={ALBUMS}
Session\DHTEnabled=false
Session\PeXEnabled=false
Session\LSDEnabled=false
Session\BTProtocol=TCP
Session\MaxActiveDownloads=2
Session\QueueingSystemEnabled=true
""")
    os.execl(binary, binary, "--confirm-legal-notice", f"--profile={home}",
             f"--webui-port={CONFIG['qbittorrentPort']}", f"--torrenting-port={CONFIG['peerPort']}")


def key(row, column):
    return norm(row["artist"]), norm(row[column])


def artists(row):
    return json.loads(row["artists"]) if row.get("artists") else [row["artist"]]


def remember(index, row, ref=None):
    add(index, artists(row), row["title"], row["album"], float(row["seconds"] or 0), ref)


def present(index, row):
    return match(index, artists(row), row["title"], row["album"], float(row["seconds"] or 0))[0] != "missing"


def pending(jobs):
    index, rows = {}, []
    for job in jobs:
        for row in job["rows"]:
            remember(index, row, len(rows))
            rows.append(row)
    return index, rows


def overlaps(jobs, group):
    index, _ = pending(jobs)
    return any(present(index, row) for row in group)


def plan(rows, existing, folders):
    groups = defaultdict(list)
    seen = {}
    for row in rows:
        if row["status"] != "missing":
            remember(seen, row)
    for row in rows:
        if row["status"] != "missing" or not all(key(row, "title")) or not float(row["seconds"]):
            continue
        if present(existing, row) or present(seen, row):
            continue
        remember(seen, row)
        groups[key(row, "album")].append(row)
    albums, songs = [], []
    for pair, group in groups.items():
        compilation = re.search("boxset|discography|collection|дискография", pair[1])
        if LIMIT["album"] and pair not in folders and len(group) >= 5 and pair[1] and not compilation:
            albums.append(group)
        else:
            songs.extend([row] for row in group)
    return {"album": sorted(albums, key=len, reverse=True), "song": songs}


def inventory():
    cache_path = STATE / "tags.json"
    cache = json.loads(cache_path.read_text()) if cache_path.exists() else {}
    tracks = library(MUSIC, cache)
    folders = {(artist, album) for (artist, _), records in tracks.items() for album, _, _ in records if album}
    write(cache_path, json.dumps(cache))
    return tracks, folders


def request(url, **kw):
    method = "POST" if "data" in kw or "json" in kw or "files" in kw else "GET"
    response = LOCAL.request(method, url, allow_redirects=False, timeout=70, **kw)
    response.raise_for_status()
    if response.is_redirect:
        raise ValueError("redirect")
    return response


def sl(path, **kw):
    return request(SL + path, headers={"X-API-Key": secret("api")}, **kw)


def choose(group, responses):
    row = group[0]
    artist, title = key(row, "title")
    choices = []
    for user in responses:
        if not user.get("hasFreeUploadSlot"):
            continue
        for item in user.get("files", []):
            if item.get("isLocked"):
                continue
            path = PureWindowsPath(item["filename"])
            seconds = item.get("length") or 0
            if path.suffix.lower() != ".flac" or abs(seconds - float(row["seconds"])) > TOLERANCE:
                continue
            if not 1024 ** 2 <= item["size"] <= 150 * 1024 ** 2:
                continue
            stem = norm(re.sub(r"^\s*\d{1,3}[\s._-]+", "", path.stem))
            if stem not in {title, artist + title} or artist not in norm(str(path)):
                continue
            choices.append((user.get("uploadSpeed", 0), user["username"], item))
    return max(choices, key=lambda x: x[0], default=None)


def soul(group):
    row = group[0]
    query = row["artist"] + " " + row["title"]
    search = next((s["id"] for s in sl("searches").json()
                   if s["searchText"] == query and s.get("isComplete") and s["responseCount"]), None)
    if not search:
        search = str(uuid.uuid4())
        sl("searches", json={"id": search, "searchText": query, "searchTimeout": 10000,
                             "fileLimit": 2000, "responseLimit": 80})
        for _ in range(25):
            time.sleep(2)
            if sl(f"searches/{search}").json().get("isComplete"):
                break
        else:
            raise TimeoutError("search")
    result = choose(group, sl(f"searches/{search}/responses").json())
    if not result:
        return None
    _, user, item = result
    batch = str(uuid.uuid4())

    def add():
        try:
            response = sl("transfers/downloads/batches", json={
                "id": batch, "username": user, "files": [{"filename": item["filename"], "size": item["size"]}],
            })
        except requests.HTTPError as error:
            if error.response.status_code in {400, 403, 404, 429}:
                raise Rejected from error
            raise
        if response.status_code == 200 and response.json().get("failures"):
            raise Rejected
        if response.status_code != 201:
            raise RuntimeError("queue")

    return item["size"], batch, add


def metadata(raw, group):
    meta = fastbencode.bdecode(raw)
    data = meta[b"info"]
    files = data.get(b"files", [])
    if not files or len(files) > 400 or b"meta version" in data or b"symlink path" in data:
        return None
    names, total = [], 0
    for file in files:
        parts = [data[b"name"], *file[b"path"]]
        if any(p in (b"", b".", b"..") or re.search(rb"[/\\\x00-\x1f]", p) for p in parts):
            return None
        if b"symlink path" in file or b"l" in file.get(b"attr", b"") or file[b"length"] < 0:
            return None
        total += file[b"length"]
        if parts[-1].lower().endswith(b".flac"):
            names.append(norm(parts[-1][:-5].decode("utf8", "ignore")))
    hits = sum(any(norm(row["title"]) in name for name in names) for row in group)
    if hits < max(3, len(group) // 2) or total > 2 * GIB or len(names) > 45:
        return None
    return total, hashlib.sha1(fastbencode.bencode(data)).hexdigest()


def indexers():
    order = {norm(name): rank for rank, name in enumerate(CONFIG["indexers"])}
    configured = request(CONFIG["prowlarrApi"] + "/indexer", headers=header("prowlarr")).json()
    enabled = [(order[norm(i["name"])], int(i["id"])) for i in configured
               if i.get("enable") and norm(i["name"]) in order]
    return [i for _, i in sorted(enabled)]


class Rejected(Exception):
    pass


class Unavailable(Exception):
    pass


def torrent(group, sources, stats):
    row = group[0]
    artist, album = key(row, "album")
    query = row["artist"] + " " + row["album"]
    reached = False
    for index in sources:
        try:
            response = request(f"{PROW}/{index}/api", headers=header("prowlarr"),
                               params={"t": "search", "q": query, "cat": "3000"})
        except requests.HTTPError as error:
            stats[f"index_{index}"] = error.response.status_code
            continue
        feed = ET.fromstring(response.content)
        if feed.tag != "rss" or feed.find(".//error") is not None:
            stats[f"index_{index}"] = "invalid"
            continue
        reached = True
        stats[f"index_{index}"] = 200
        attempts = 0
        for item in feed.iter("item"):
            stats["results"] = stats.get("results", 0) + 1
            title = norm(item.findtext("title", ""))
            if not all(x in title for x in (artist, album, "flac")):
                continue
            if re.search("discography|дискография|boxset", title):
                continue
            link = item.findtext("link", "")
            parsed = urlsplit(link)
            if parsed.scheme != "http" or parsed.netloc not in (f"localhost:{CONFIG['prowlarrPort']}", urlsplit(PROW).netloc):
                continue
            if not parsed.path.startswith(f"/{index}/download"):
                continue
            if attempts >= 3:
                break
            attempts += 1
            try:
                raw = request(link, headers=header("prowlarr")).content
            except requests.HTTPError as error:
                stats["download_errors"] = stats.get("download_errors", 0) + 1
                if error.response.status_code == 429:
                    break
                continue
            if len(raw) > 8 * 1024 * 1024 or not raw.startswith(b"d"):
                continue
            try:
                check = metadata(raw, group)
            except (ValueError, KeyError, TypeError):
                continue
            if not check:
                stats["rejected"] = stats.get("rejected", 0) + 1
                continue
            size, digest = check
            def add():
                response = request(QB + "torrents/add", data={"savepath": str(ALBUMS / digest)},
                                   files={"torrents": ("album.torrent", raw)})
                if digest not in response.json()["added_torrent_ids"]:
                    raise RuntimeError("queue")
            return size, digest, add
    if not reached:
        raise Unavailable
    return None


def budget(jobs, size, free):
    return free >= RESERVE + 2 * (size + sum(j["bytes"] for j in jobs))


def reserve(jobs, kind, group, size, free, reference):
    if not budget(jobs, size, free) or sum(j["kind"] == kind for j in jobs) >= LIMIT[kind]:
        return False
    if overlaps(jobs, group):
        return False
    jobs.append({"kind": kind, "rows": group, "bytes": size, "status": "reserved", "reference": reference})
    return True


def publish(path, row):
    folder = TARGET / hashlib.sha256((row["artist"] + "\n" + row["album"]).encode()).hexdigest()[:16]
    folder.mkdir(mode=0o750, exist_ok=True)
    if folder.is_symlink():
        raise ValueError("directory")
    filename = re.sub(r"[/\\\x00-\x1f]", "_", row["artist"] + " - " + row["title"])[:52].strip(". ")
    name = folder / (filename + " [" + re.sub(r"\D", "", row["id"])[:24] + "].flac")
    if name.exists() or name.is_symlink():
        return "skipped"
    if shutil.disk_usage(MEDIA).free < RESERVE + path.stat().st_size:
        return "disk_limit"
    with tempfile.TemporaryDirectory(dir=folder) as tmp:
        target = Path(tmp) / "music.flac"
        with path.open("rb") as src, target.open("xb") as dst:
            fcntl.ioctl(dst, fcntl.FICLONE, src.fileno())
        check = subprocess.run(["flac", "--test", "--silent", "--", target],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if check.returncode:
            return "invalid_flac"
        target.chmod(0o640)
        os.link(target, name)
    return "published"


def completed_albums(torrents, stats):
    states = Counter()
    completed = []
    remaining = seeds = speed = 0
    for torrent in torrents:
        state = torrent["state"]
        if not re.fullmatch("[0-9a-f]{40}", torrent["hash"]):
            states["invalid"] += 1
            continue
        if state in {"uploading", "pausedUP", "stoppedUP", "queuedUP", "stalledUP", "forcedUP"}:
            if torrent["progress"] == 1 and torrent.get("amount_left") == 0:
                states["ready"] += 1
                completed.append(ALBUMS / torrent["hash"])
            else:
                states["inconsistent"] += 1
            continue
        bucket = {
            "downloading": "downloading", "forcedDL": "downloading", "stalledDL": "stalled",
            "queuedDL": "queued", "stoppedDL": "stopped", "pausedDL": "stopped",
            "checkingUP": "checking", "checkingDL": "checking", "checkingResumeData": "checking",
            "error": "error", "missingFiles": "error", "moving": "moving", "metaDL": "metadata",
        }.get(state, "other")
        states[bucket] += 1
        remaining += max(0, torrent.get("amount_left", 0))
        seeds += max(0, torrent.get("num_seeds", 0))
        speed += max(0, torrent.get("dlspeed", 0))
    stats.update(torrents=len(torrents), completed=len(completed), album_states=states,
                 bytes_left=remaining, connected_seeds=seeds, download_bps=speed)
    return completed


def import_track(path, wanted, existing):
    tags = info(path)
    if not tags:
        return "untagged"
    names, title, seconds, album = tags
    index, rows = wanted
    status, position = match(index, names, title, album, seconds)
    if status == "missing":
        return "duration_mismatch" if any((norm(n), norm(title)) in index for n in names) else "unmatched"
    if status != "matched":
        return status
    row = rows[position]
    if present(existing, row):
        return "existing"
    result = publish(path, row)
    if result == "published":
        add(existing, names, title, album, seconds, str(path))
    return result


def import_ready(jobs, existing, completed):
    wanted = pending(jobs)
    files = {"song": Counter(), "album": Counter()}
    for root in ([SONGS / "done"] if LIMIT["song"] else []) + completed:
        if not root.is_dir() or root.is_symlink() or root.resolve() != root:
            continue
        counts = files["song" if root == SONGS / "done" else "album"]
        for path in root.rglob("*"):
            if path.suffix.lower() != ".flac" or path.is_symlink() or not path.is_file():
                continue
            counts[import_track(path, wanted, existing)] += 1
    return files


def reconcile(state, torrents):
    hashes = {t["hash"] for t in torrents}
    for job in state["jobs"]:
        if not LIMIT[job["kind"]] or job.get("status") != "reserved" or not job.get("reference"):
            continue
        reference = job["reference"]
        if job["kind"] == "album":
            if reference not in hashes:
                continue
        else:
            try:
                batch = sl(f"transfers/downloads/batches/{uuid.UUID(reference)}").json()
                if batch.get("id") != reference or not batch.get("transfers"):
                    continue
            except (requests.RequestException, ValueError):
                continue
        job["status"] = "submitted"
        state["tried"][job["kind"] + ":" + job["rows"][0]["id"]] = "submitted"


def report(state):
    write(STATE / "ledger.json", json.dumps(state, ensure_ascii=False))
    status = {k: sum(j["kind"] == k for j in state["jobs"]) for k in LIMIT}
    status.update(state["stats"])
    status["unconfirmed"] = sum(j.get("status") == "reserved" for j in state["jobs"])
    write(STATE / "status.json", json.dumps(status))


def worker():
    ledger = STATE / "ledger.json"
    state = json.loads(ledger.read_text()) if ledger.exists() else {"jobs": [], "tried": {}}
    if "completed_searches" not in state:
        state["tried"] = {k: v for k, v in state["tried"].items() if v in ("submitted", "reserved")}
        state["completed_searches"] = True
    jobs = state["jobs"]
    stats = state["stats"] = {}
    existing, folders = inventory()
    completed = []
    torrents = []
    if LIMIT["album"]:
        try:
            login = request(QB + "auth/login", data={"username": "local", "password": secret("qb")},
                            headers={"Referer": QB_ORIGIN})
            if not login.cookies:
                raise RuntimeError("login")
            torrents = request(QB + "torrents/info").json()
            completed = completed_albums(torrents, stats)
        except Exception as error:
            stats["album_error"] = type(error).__name__
    reconcile(state, torrents)
    stats["files"] = import_ready(jobs, existing, completed)
    stats["available"] = sum(present(existing, r) for j in jobs for r in j["rows"])
    try:
        with LIKES.open(encoding="utf-8-sig", newline="") as src:
            age = time.time() - os.fstat(src.fileno()).st_mtime
            rows = list(csv.DictReader(src))
        if not rows or not 0 <= age < CONFIG["maxLikesAgeHours"] * 3600:
            stats["likes_error"] = "stale" if rows else "empty"
    except (OSError, UnicodeError, csv.Error) as error:
        stats["likes_error"] = type(error).__name__
    report(state)
    if "likes_error" in stats:
        return
    if LIMIT["album"] and "album_error" not in stats:
        try:
            sources = indexers()
            stats["sources"] = len(sources)
            if not sources:
                raise Unavailable
            if state.get("sources") != sources:
                state["tried"] = {k: v for k, v in state["tried"].items()
                                  if not k.startswith("album:") or v in ("submitted", "reserved")}
                state["sources"] = sources
            lidarr = CONFIG["lidarrApi"] + "/"
            artists = {a["id"]: a["artistName"] for a in request(lidarr + "artist", headers=header("lidarr")).json()}
            albums = request(lidarr + "album", headers=header("lidarr")).json()
            for album in albums:
                if (album.get("statistics") or {}).get("trackFileCount") and album["artistId"] in artists:
                    folders.add((norm(artists[album["artistId"]]), norm(album["title"])))
        except Exception as error:
            stats["album_error"] = type(error).__name__
    if LIMIT["song"]:
        try:
            server = sl("server").json()
            if not server.get("isLoggedIn"):
                stats["song_error"] = "offline"
        except Exception as error:
            stats["song_error"] = type(error).__name__
    report(state)
    candidates = plan(rows, existing, folders)
    for kind, fetch in (("album", lambda group: torrent(group, sources, stats)), ("song", soul)):
        if not LIMIT[kind] or kind + "_error" in stats:
            continue
        attempts = 0
        for group in candidates[kind]:
            if sum(j["kind"] == kind for j in jobs) >= LIMIT[kind] or attempts >= (22 if kind == "song" else 6):
                break
            if overlaps(jobs, group):
                continue
            token = kind + ":" + group[0]["id"]
            if sum(t.startswith(kind + ":") for t in state["tried"]) >= (120 if kind == "song" else 36):
                stats[kind + "_search_limit"] = True
                break
            if token in state["tried"]:
                continue
            if not budget(jobs, 2 * GIB if kind == "album" else 150 * 1024 ** 2, shutil.disk_usage(MEDIA).free):
                stats["disk_limit"] = True
                break
            attempts += 1
            state["tried"][token] = "search"
            stats[kind + "_attempts"] = attempts
            report(state)
            try:
                result = fetch(group)
                if not result:
                    state["tried"][token] = "no_match"
                    continue
                size, reference, enqueue = result
                if not reserve(jobs, kind, group, size, shutil.disk_usage(MEDIA).free, reference):
                    del state["tried"][token]
                    continue
                state["tried"][token] = "reserved"
                report(state)
                try:
                    enqueue()
                except Rejected:
                    jobs.pop()
                    state["tried"][token] = "rejected"
                    stats[kind + "_last_error"] = "rejected"
                    break
                jobs[-1]["status"] = "submitted"
                state["tried"][token] = "submitted"
            except Unavailable:
                del state["tried"][token]
                stats["album_error"] = "unavailable"
                break
            except Exception as error:
                if state["tried"][token] != "reserved":
                    state["tried"][token] = type(error).__name__
                stats[kind + "_last_error"] = type(error).__name__
                if isinstance(error, requests.RequestException):
                    break
            finally:
                report(state)
        report(state)


if __name__ == "__main__":
    try:
        if sys.argv[1] == "run":
            worker()
        else:
            daemon(*sys.argv[1:])
    except Exception as error:
        sys.exit(type(error).__name__)

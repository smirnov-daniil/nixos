import sqlite3
import sys
from contextlib import closing
from pathlib import Path


def snapshot(source, target):
    if not source.is_file() or source.resolve() != source:
        raise ValueError(f"Unexpected database path {source}")
    with closing(sqlite3.connect(source.as_uri() + "?mode=ro", uri=True, timeout=30)) as src:
        with closing(sqlite3.connect(target)) as dst:
            src.execute("PRAGMA trusted_schema=OFF")
            dst.execute("PRAGMA trusted_schema=OFF")
            src.backup(dst, pages=512, sleep=0.1)
            if dst.execute("PRAGMA quick_check").fetchall() != [("ok",)]:
                raise ValueError(f"Invalid database {source}")


if __name__ == "__main__":
    root, output = map(Path, sys.argv[1:])
    output.mkdir(mode=0o700)
    for name in ("lidarr", "radarr", "sonarr", "prowlarr"):
        snapshot(root / name / (name + ".db"), output / (name + ".db"))
    for name, path in (
        ("jellyfin", "jellyfin/data/data/jellyfin.db"),
        ("bazarr", "bazarr/db/bazarr.db"),
        ("seerr", "seerr/db/db.sqlite3"),
    ):
        snapshot(root / path, output / (name + ".db"))
    for name, path in (
        ("navidrome", "navidrome/navidrome.db"),
        ("kuma", "private/uptime-kuma/kuma.db"),
        ("scrutiny", "private/scrutiny/scrutiny.db"),
        ("beets", "tai-beets/library.db"),
    ):
        source = root.parent / path
        if source.exists():
            snapshot(source, output / (name + ".db"))

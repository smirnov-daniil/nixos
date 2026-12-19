import json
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
    manifest, output = map(Path, sys.argv[1:])
    databases = json.loads(manifest.read_bytes())
    output.mkdir(mode=0o700)
    for group in ("required", "optional"):
        for name, path in databases[group].items():
            source = Path(path)
            if group == "required" or source.exists():
                snapshot(source, output / (name + ".db"))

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


def cleanup(directory, databases):
    if directory.is_symlink() or directory.resolve() != directory.absolute():
        raise ValueError(f"Unexpected cache path {directory}")
    if not directory.exists():
        return
    if directory.stat().st_mode & 0o077:
        raise ValueError(f"Unsafe cache permissions {directory}")
    expected = {"jellystat.dump"}
    for names in databases.values():
        for name in names:
            expected.update(name + ".db" + suffix for suffix in ("", "-wal", "-shm", "-journal"))
    files = list(directory.iterdir())
    if any(f.name not in expected or f.is_symlink() or not f.is_file() for f in files):
        raise ValueError(f"Unexpected contents in {directory}")
    for path in files:
        path.unlink()
    directory.rmdir()


if __name__ == "__main__":
    manifest, output = map(Path, sys.argv[1:3])
    databases = json.loads(manifest.read_bytes())
    cleanup(output, databases)
    if sys.argv[3:] == ["--cleanup"]:
        sys.exit(0)
    output.mkdir(mode=0o700)
    for group in ("required", "optional"):
        for name, path in databases[group].items():
            source = Path(path)
            if group == "required" or source.exists() or source.is_symlink():
                snapshot(source, output / (name + ".db"))

import json
import sqlite3
import sys
from contextlib import closing
from pathlib import Path


def apply(db, cfg):
    with db:
        db.execute("BEGIN IMMEDIATE")
        for key, name, raw in db.execute("SELECT Id,Name,Items FROM QualityProfiles"):
            if name not in cfg["profiles"]:
                continue
            items = json.loads(raw)
            preferred = []
            remaining = []
            for item in items:
                children = item.get("items") or []
                if not item.get("allowed"):
                    remaining.append(item)
                elif item.get("quality") in cfg["preferred"]:
                    preferred.append(item)
                elif children and all(child.get("quality") in cfg["preferred"] for child in children):
                    preferred.append(item)
                else:
                    remaining.append(item)
            updated = remaining + preferred
            if updated != items:
                db.execute("UPDATE QualityProfiles SET Items=? WHERE Id=?", (json.dumps(updated), key))


if __name__ == "__main__":
    app, state, config = sys.argv[1:]
    if app != "lidarr":
        sys.exit("Expected lidarr")
    path = (Path(state) / "lidarr.db").absolute().as_uri()
    with closing(sqlite3.connect(f"{path}?mode=rw", uri=True, timeout=15)) as db:
        apply(db, json.loads(Path(config).read_bytes()))

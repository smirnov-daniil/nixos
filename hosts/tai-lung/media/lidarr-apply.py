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
                elif children:
                    matches = [child for child in children if child.get("quality") in cfg["preferred"] and child.get("allowed")]
                    if len(matches) == len(children):
                        preferred.append(item)
                    else:
                        preferred.extend(matches)
                        remaining.append({**item, "items": [child for child in children if child not in matches]})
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

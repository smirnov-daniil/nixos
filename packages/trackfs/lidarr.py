import json
import logging
import os
import subprocess
import sys
from pathlib import Path


def mounts(view, library, strict):
    if not view.is_mount() or not os.statvfs(view).f_flag & os.ST_RDONLY:
        raise ValueError("TrackFS is not mounted read-only")
    manifest = json.loads((view.parent / "albums.json").read_bytes())
    if strict and not manifest["complete"]:
        raise ValueError("Incomplete TrackFS catalogs")
    folder = manifest["folder"]
    if not folder or Path(folder).name != folder or folder == "..":
        raise ValueError("Invalid CUE folder")
    paths = [folder, *manifest["albums"]]
    if len(set(paths)) != len(paths):
        raise ValueError("Duplicate TrackFS path")
    args = []
    for name in paths:
        path = Path(name)
        if path.is_absolute() or ".." in path.parts or str(path) != name:
            raise ValueError("Invalid TrackFS path")
        if name != folder and (len(path.parts) != 2 or path.parts[0] == folder):
            raise ValueError("Invalid album path")
        source, target = view / path, library / path
        if source.resolve(strict=True) != source or not source.is_dir() or target.resolve() != target:
            raise ValueError(f"Unsafe bind for {name}")
        if name != folder and not target.is_dir():
            raise ValueError(f"Missing album {name}")
        args.extend(["--ro-bind", str(source), str(target)])
    return args


if __name__ == "__main__":
    _, bwrap, view, library, mode, *command = sys.argv
    strict = mode == "strict"
    try:
        binds = mounts(Path(view), Path(library), strict)
        sandbox = [bwrap, "--bind", "/", "/", "--dev-bind", "/dev", "/dev", *binds]
        if strict:
            os.execv(bwrap, [*sandbox, "--", *command])
        start = ["/bin/sh", "-c", 'echo ready; exec "$@" >&2', "lidarr", *command]
        with subprocess.Popen([*sandbox, "--", *start], stdout=subprocess.PIPE) as child:
            started = child.stdout.readline()
            result = child.wait()
        if started or result != 1:
            sys.exit(result)
        raise ValueError("Cannot start bubblewrap")
    except (OSError, ValueError, KeyError, TypeError) as error:
        if strict:
            raise
        logging.warning("Starting Lidarr on writable originals without TrackFS: %s", error)
    os.execv(command[0], command)

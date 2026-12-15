import json
from pathlib import Path
import re


def nixpkgs(lock):
    nodes = lock["nodes"]
    return nodes[nodes[lock["root"]]["inputs"]["nixpkgs"]]


def sync(root):
    pin = nixpkgs(json.loads((root / "flake.lock").read_text()))["locked"]
    source = {key: pin[key] for key in ("type", "owner", "repo")}
    if (source != {"type": "github", "owner": "NixOS", "repo": "nixpkgs"}
            or not re.fullmatch("[0-9a-f]{40}", pin["rev"])):
        raise ValueError("Expected a locked github:NixOS/nixpkgs revision")

    yaml = root / "devenv.yaml"
    lock = root / "devenv.lock"
    shell = json.loads(lock.read_text())
    node = nixpkgs(shell)
    node["locked"] = pin
    node["original"] = source | {"rev": pin["rev"]}
    updated, count = re.subn(
        r"(?m)(^  nixpkgs:\n    url: github:NixOS/nixpkgs/)[0-9a-f]{40}$",
        lambda match: match[1] + pin["rev"], yaml.read_text(),
    )
    if count != 1:
        raise ValueError("Expected one pinned inputs.nixpkgs.url in devenv.yaml")
    for path, content in [(yaml, updated), (lock, json.dumps(shell, indent=2, sort_keys=True))]:
        if path.read_text() != content:
            path.write_text(content)


if __name__ == "__main__":
    sync(Path(__file__).resolve().parents[1])

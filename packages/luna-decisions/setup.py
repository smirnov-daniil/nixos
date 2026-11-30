"""Explicitly register the packaged Decisions MCP, preserving personal settings."""

import argparse
from datetime import datetime, timezone
import os
from pathlib import Path
import shutil
import tempfile

import tomlkit


ENV_VARS = ["OPENAI_API_KEY", "OPENAI_ORG_ID", "OPENAI_PROJECT_ID",
            "LUNA_DECISIONS_API_KEY_FILE", "XDG_CONFIG_HOME"]


def configure(path: Path, command: str) -> bool:
    if path.is_symlink():
        raise ValueError(f"Refusing to overwrite managed config symlink: {path}")
    original = path.read_text() if path.exists() else ""
    document = tomlkit.parse(original)
    if "mcp_servers" not in document:
        document["mcp_servers"] = tomlkit.table()
    servers = document["mcp_servers"]
    if "luna-decisions" not in servers:
        servers["luna-decisions"] = tomlkit.table()
    server = servers["luna-decisions"]
    if "url" in server or ("command" in server and
                           Path(server["command"]).name != "luna-decisions-mcp"):
        raise ValueError("MCP name luna-decisions is already used by another server")
    server["command"] = command
    server["args"] = []
    server["enabled"] = True
    server["env_vars"] = sorted(set(server.get("env_vars", [])) | set(ENV_VARS))
    server.setdefault("startup_timeout_sec", 15)
    server.setdefault("tool_timeout_sec", 60)
    updated = tomlkit.dumps(document)
    if updated == original:
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")
        backup = path.with_name(f"{path.name}.before-luna-decisions-{stamp}")
        shutil.copy2(path, backup)
        backup.chmod(0o600)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as handle:
            temporary = Path(handle.name)
            handle.write(updated)
        temporary.replace(path)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", help="Absolute path to luna-decisions-mcp")
    args = parser.parse_args()
    command = Path(args.command).expanduser().absolute()
    if not command.is_file() or not os.access(command, os.X_OK):
        parser.error("The MCP executable must exist and be executable")
    path = Path(os.environ.get("CODEX_HOME", Path.home() / ".codex")) / "config.toml"
    try:
        changed = configure(path, str(command))
    except (OSError, ValueError) as exc:
        parser.exit(1, f"{exc}\n")
    print(f"{'Registered' if changed else 'Already registered'} luna-decisions in {path}")
    print("Restart Codex or reload MCP servers to discover luna_decide.")


if __name__ == "__main__":
    main()

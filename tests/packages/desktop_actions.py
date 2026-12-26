import json
import os
import re
import shlex
import sys
import tomllib
from pathlib import Path

import yaml


def bindings(kdl, toml):
    source = Path(kdl).read_text()
    niri = {name: shlex.split(args) for name, args in re.findall(
        r'"([^"]+)"\s*\{\s*"spawn"\s+([^\n]+)', source
    )}
    keys = tomllib.loads(Path(toml).read_text())["keybinds"]
    assert keys["Mod+Shift+Escape"] == "session-quit"
    assert '"Mod+Shift+Escape"' not in source
    assert keys["Mod+WheelDown"] == "window-focus-left"
    assert '"Mod+WheelScrollDown"' in source
    assert keys["XF86AudioRaiseVolume"]["repeat"]
    assert not keys["Mod+Return"]["repeat"]
    return niri, keys


def check_spawns(niri, keys, niri_only):
    spawned = {key for key, value in keys.items() if isinstance(value, dict)}
    assert niri.keys() - spawned == niri_only
    for key in spawned:
        assert shlex.split(keys[key]["action"]) == ["spawn", *niri[key]], key


def menu(command):
    script, = command
    args = shlex.split(Path(script).read_text(), comments=True)
    assert args[1:5] == ["ipc", "call", "shortcuts", "toggle"]
    assert args[6:8] == ["||", "exec"]
    ipc = json.loads(args[5])["menu"]
    wrapper = Path(args[8]).read_text()
    config, = re.findall(r'(/nix/store/[a-z0-9]+-config\.yaml)', wrapper)
    fallback = yaml.safe_load(Path(config).read_text())["menu"]
    assert [(e["key"], e["desc"], shlex.split(e["cmd"])) for e in fallback] == [
        (e["key"], e["desc"], e["argv"]) for e in ipc
    ]
    return {entry["key"]: entry for entry in ipc}


terminal = os.environ["terminal"]
browser = os.environ["browser"]
launch = [terminal, "--title=Menu item", "-e"]
assert shlex.split(os.environ["terminalCommand"]) == launch
assert json.loads(Path(os.environ["actions"]).read_text())["terminalCommand"] == launch

both, other = bindings(*sys.argv[1:3])
check_spawns(both, other, {"Mod+P"})
assert both["Mod+T"] == both["Mod+Return"] == [terminal]
items = menu(both["Mod+I"])
assert items["p"]["argv"] == [browser, "https://player.example/"]
for key, shortcut in {"n": "Mod+N", "v": "Mod+V", "w": "Mod+Tab", "t": "Mod+Y", "f": "Mod+B"}.items():
    assert items[key]["argv"] == both[shortcut]

selected, umbriel = bindings(*sys.argv[3:5])
check_spawns(selected, umbriel, set())
assert "Mod+N" not in selected and "Mod+N" not in umbriel
assert selected["Mod+Return"] == [terminal]
items = menu(selected["Mod+P"])
assert list(items) == list("cnvwfdms")
assert "".join(e["ru"] for e in items.values()) == "стмцавьы"
assert items["n"]["argv"][-4:] == ["ipc", "call", "history", "toggle"]
assert items["f"]["desc"] == "Chromium"
assert items["f"]["argv"] == selected["Mod+B"] == [browser]
assert items["d"]["argv"] == [browser, "https://discord.com/app"]
assert items["m"]["argv"] == [browser, "https://music.youtube.com"]

external, external_keys = bindings(*sys.argv[5:7])
check_spawns(external, external_keys, set())
assert "Mod+N" not in external and "Mod+N" not in external_keys
assert "n" not in menu(external["Mod+D"])
daemon = sys.argv[7]
for path in sys.argv[1:5]:
    assert daemon not in Path(path).read_text()
kdl_commands = re.findall(r'"spawn-at-startup" "([^"]+)"', Path(sys.argv[5]).read_text())
toml_commands = tomllib.loads(Path(sys.argv[6]).read_text())["general"]["autostart"]
for commands in (kdl_commands, toml_commands):
    assert commands.count(daemon) == 1
    idle = Path(commands[-1]).read_text()
    assert re.findall(r"timeout (\d+) ", idle) == ["41", "81"]
    assert [Path(cmd).name for cmd in commands] == ["session-notifications", "quickshell", "clipboard-watcher", "idle"]

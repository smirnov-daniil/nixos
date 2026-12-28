import json
import os
import subprocess
import sys
from pathlib import Path


def run(*args):
    return subprocess.check_output(args, text=True, timeout=8).strip()


def processes():
    for path in Path("/proc").glob("[0-9]*"):
        try:
            if path.stat().st_uid != os.getuid():
                continue
            args = path.joinpath("cmdline").read_bytes().decode().strip("\0").split("\0")
            if args[0]:
                yield path, args
        except (FileNotFoundError, ProcessLookupError, PermissionError):
            continue


def one(rows):
    matches = list(rows)
    assert len(matches) == 1, matches
    return matches[0]


def notification_owner():
    def bus(method):
        return run("busctl", "--user", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus",
                   "org.freedesktop.DBus", method, "s", "org.freedesktop.Notifications")

    assert bus("ListQueuedOwners").startswith("as 1 ")
    return bus("GetConnectionUnixProcessID")


def idle_lock(procs):
    idle = one(args for _, args in procs if Path(args[0]).name == "swayidle")
    lock = idle[idle.index("lock") + 1]
    assert lock == idle[idle.index("timeout") + 2] == idle[idle.index("before-sleep") + 1]
    assert lock.startswith("/nix/store/") and lock.endswith("/bin/desktop-lock")
    assert [idle[i + 1] for i, arg in enumerate(idle) if arg == "timeout"] == ["300", "600"]
    return idle, lock


expected = json.loads(Path("/etc/session-vars.json").read_text())
if sys.argv[1] in ("text", "clean", "niri", "umbriel"):
    for key in expected.keys() & os.environ.keys():
        assert sys.argv[1] == "umbriel" and key in ("XCURSOR_THEME", "XCURSOR_SIZE"), key
        assert os.environ[key] == expected[key], (key, os.environ[key], expected[key])


def check(name, notifications):
    other = "umbriel" if name == "niri" else "niri"
    start = "niri-session" if name == "niri" else "start-umbriel"
    socket = name.upper() + "_SOCKET"
    stale = other.upper() + "_SOCKET"
    assert os.environ["XDG_CURRENT_DESKTOP"].lower() == name
    assert os.environ["XDG_SESSION_TYPE"] == "wayland"
    assert stale not in os.environ
    ipc = Path(os.environ[socket])
    assert ipc.is_socket(), ipc
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    assert (runtime / os.environ["WAYLAND_DISPLAY"]).is_socket()
    pid = run("systemctl", "--user", "show", f"{name}.service", "-p", "MainPID", "--value")
    exe = Path(f"/proc/{pid}/exe").readlink().name
    assert name in exe, exe
    assert run("systemctl", "--user", "show", f"{other}.service", "-p", "MainPID", "--value") == "0"
    procs = list(processes())
    launcher = one(Path(arg).name for _, args in procs for arg in args[:2]
                   if Path(arg).name in ("niri-session", "start-umbriel"))
    assert launcher == start, launcher
    shells = [path for path, args in procs if "quickshell" in Path(args[0]).name]
    if notifications == "waybar":
        assert not shells and not Path("/run/current-system/sw/bin/quickshell").exists()
        panel = one(path for path, args in procs if "waybar" in Path(args[0]).name)
        assert "waybar" in panel.joinpath("exe").readlink().name
    else:
        panel = one(shells)
    daemons = [path for path, args in procs if Path(args[0]).name == "mako"]
    if notifications in ("mako", "waybar"):
        owner = one(daemons)
    else:
        assert not daemons and notifications == "quickshell"
        owner = panel
    for process in {panel, owner, Path(f"/proc/{pid}")}:
        entries = process.joinpath("environ").read_bytes().split(b"\0")
        env = dict(item.decode().split("=", 1) for item in entries if b"=" in item)
        for key, value in expected.items():
            assert env.get(key) == value, (name, process, key, env.get(key), value)
        if process == panel:
            for key in (socket, "XDG_CURRENT_DESKTOP", "WAYLAND_DISPLAY"):
                assert env[key] == os.environ[key]
            assert stale not in env
    assert notification_owner() == f"u {owner.name}"
    if notifications != "waybar":
        targets = run("/etc/session-panel", "ipc", "show")
        assert "lock" in targets and ("history" in targets) == (notifications == "quickshell"), targets
        stream = one(args for _, args in procs if "event-stream" in args or "subscribe" in args and "workspaces," in args[-1])
        assert Path(stream[0]).name == name, stream
    idle, _ = idle_lock(procs)
    blank = idle.index("600") + 1
    if name == "niri":
        assert idle[blank].endswith("/bin/niri msg action power-off-monitors")
        assert "resume" not in idle
    else:
        assert idle[blank].endswith("/bin/umbriel msg dpms-off")
        assert idle[blank + 1] == "resume"
        assert idle[blank + 2].endswith("/bin/umbriel msg dpms-on")
    one(path for path, args in procs if Path(args[0]).name == "wl-paste" and "--watch" in args and "cliphist" in args)
    if notifications != "waybar":
        assert run("/etc/session-panel", "ipc", "call", "lock", "secure") == "false"
    assert int(run("notify-send", "--print-id", f"{name} notifications")) > 0
    assert notification_owner() == f"u {owner.name}"
    print(ipc)


def clean(ipc):
    assert not Path(ipc).exists(), ipc
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    endpoints = [row.split()[-1] for row in Path("/proc/net/unix").read_text().splitlines()]
    assert not any(addr.startswith(f"{runtime}/wayland-") for addr in endpoints)
    for var in ["NIRI_SOCKET", "UMBRIEL_SOCKET", "WAYLAND_DISPLAY", "DISPLAY", "XDG_CURRENT_DESKTOP", "XDG_SESSION_TYPE"]:
        assert var not in os.environ, var
    for path, args in processes():
        exe = Path(args[0]).name
        assert exe not in ("swayidle", "wl-paste", "niri", "umbriel", "mako") and "quickshell" not in exe and "waybar" not in exe and "swaylock" not in exe, path
    assert "org.freedesktop.Notifications" not in run("busctl", "--user", "--acquired", "list")


if sys.argv[1] == "text":
    sys.exit(0)
if sys.argv[1] == "clean":
    clean(sys.argv[2])
elif sys.argv[1] == "swaylock":
    _, command = idle_lock(processes())
    run("systemd-run", "--user", "--collect", "--unit=test-lock", "--service-type=forking", command)
    group = run("systemctl", "--user", "show", "test-lock.service", "-p", "ControlGroup", "--value")
    assert group.endswith("/test-lock.service"), group
    pids = Path(f"/sys/fs/cgroup{group}/cgroup.procs").read_text().split()
    assert any("swaylock" in Path(f"/proc/{pid}/exe").readlink().name for pid in pids), pids
elif sys.argv[1] == "lock":
    _, command = idle_lock(processes())
    run(command)
else:
    check(sys.argv[1], sys.argv[2])

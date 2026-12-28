import datetime as dt
import secrets
import shlex


timeout = dt.timedelta(seconds=45)
user = "systemd-run --user -M desktop@.host --pipe --quiet --wait"
bin_dir = "/run/current-system/sw/bin"
probe = f"{user} {bin_dir}/python3 /etc/probe-session.py"
manager = "systemctl show user@1000.service --property MainPID --value"


def select_session(machine, name):
    machine.send_key("f2")
    machine.wait_until_tty_matches("1", r"(?is)niri.*umbriel|umbriel.*niri", timeout=timeout)
    menu = machine.get_tty_text("1").lower()
    machine.send_key("home")
    top = min(("niri", "umbriel"), key=menu.index)
    if name != top:
        machine.send_key("down")
    machine.send_key("ret")


def inspect_session(machine, args):
    command = f"{probe} {args}"
    try:
        return machine.wait_until_succeeds(command, timeout=timeout).strip()
    except Exception:
        print(machine.execute("ps -U desktop -o pid,comm")[1])
        print(machine.execute(command + " 2>&1")[1])
        raise


def login(machine, first, second, notifications):
    machine.start()
    machine.wait_for_unit("greetd.service")
    machine.wait_for_unit("user@1000.service")
    initial = machine.succeed(manager)
    machine.succeed(f"su - desktop -c '{bin_dir}/python3 /etc/probe-session.py text'")
    machine.succeed(f"{probe} clean /nonexistent")
    challenge = secrets.token_hex(8)
    status, _ = machine.execute(f"printf '%s\\n' desktop:{challenge} | chpasswd")
    assert status == 0
    machine.wait_until_tty_matches("1", r"(?i)login|username|user:", timeout=timeout)
    for name in (first, second):
        with subtest(f"{notifications}, {first} first: log into {name}"):
            if name == first:
                machine.send_chars("desktop\n")
            else:
                select_session(machine, name)
            machine.wait_until_tty_matches("1", "(?i)password", timeout=timeout)
            for key in challenge:
                machine.send_key(key, log=False)
            machine.send_key("ret")
            ipc = inspect_session(machine, f"{name} {notifications}")
            assert machine.succeed(manager) == initial
            machine.succeed(
                f"systemd-run --user -M desktop@.host --quiet --collect {bin_dir}/wl-copy --foreground login-{name}"
            )
            machine.wait_until_succeeds(f"{user} {bin_dir}/cliphist list | grep -F login-{name}", timeout=timeout)
            if name == second or notifications == "waybar":
                if notifications == "waybar":
                    machine.succeed(f"{probe} swaylock")
                else:
                    machine.succeed(f"{probe} lock")
                    machine.wait_until_succeeds(f"{user} /etc/session-panel ipc call lock secure | grep -Fx true", timeout=timeout)
            quit_cmd = "niri msg action quit -s" if name == "niri" else "umbriel msg session-quit skip-confirmation"
            status, diagnostic = machine.execute(f"{user} {bin_dir}/{quit_cmd} 2>&1")
            if status:
                assert name == "niri" and "error communicating with niri" in diagnostic, diagnostic
            machine.wait_until_tty_matches("1", "(?i)password", timeout=timeout)
            inspect_session(machine, "clean " + shlex.quote(ipc))
            assert machine.succeed(manager) == initial
    machine.shutdown()


login(waybarfirst, "niri", "umbriel", "waybar")
login(makoniri, "niri", "umbriel", "mako")
login(makoumbriel, "umbriel", "niri", "mako")
login(nirifirst, "niri", "umbriel", "quickshell")
login(umbrielfirst, "umbriel", "niri", "quickshell")

import contextlib
import json
import os
from pathlib import Path
import pwd
import subprocess
import sys
import tempfile
import time


@contextlib.contextmanager
def fixture(rex, shell, base=None):
    with tempfile.TemporaryDirectory(prefix="rex-") as temporary:
        root = Path(temporary)
        environment = {
            **(base or {}),
            "PATH": (base or os.environ)["PATH"],
            "HOME": temporary,
            "SHELL": shell,
            "TERM": "xterm-256color",
            "REX_CGROUP_DELEGATED": "0",
        }
        for variable, relative in (
            ("XDG_CONFIG_HOME", "config"),
            ("XDG_STATE_HOME", "state"),
            ("XDG_RUNTIME_DIR", "run"),
            ("REX_RUNTIME_DIR", "run/rex"),
        ):
            path = root / relative
            path.mkdir(mode=0o700, parents=True, exist_ok=True)
            environment[variable] = str(path)
        socket = str(root / "run/rex/server.sock")
        user = pwd.getpwuid(os.getuid())
        binaries = root / "bin"
        binaries.mkdir()
        getent = binaries / "getent"
        getent.write_text(
            f"#!{shell}\n"
            'test "$#" -le 2 && test "$1" = passwd || exit 2\n'
            f'case "${{2-{user.pw_name}}}" in {user.pw_name}|{user.pw_uid}) ;; *) exit 2 ;; esac\n'
            f"printf '%s\\n' '{user.pw_name}:x:{user.pw_uid}:{user.pw_gid}:Rex test:{temporary}:{shell}'\n"
        )
        getent.chmod(0o755)
        environment["PATH"] = str(binaries) + os.pathsep + environment["PATH"]

        def run(*arguments, check=True):
            result = subprocess.run(
                arguments, env=environment, capture_output=True, text=True, timeout=15
            )
            if check and result.returncode:
                raise RuntimeError(f"{arguments}: {result.stdout}\n{result.stderr}")
            return result

        def cli(*arguments, **kwargs):
            return run(rex, "-S", socket, "--autostart=false", "--timeout=2s", *arguments, **kwargs)

        @contextlib.contextmanager
        def server():
            with (root / "server.log").open("w+") as log:
                process = subprocess.Popen(
                    [rex, "server", "run", "--listen", socket, "--state-dir",
                     str(root / "state/rex"), "--config", "/dev/null"],
                    env=environment, stdout=log, stderr=subprocess.STDOUT,
                )
                try:
                    deadline = time.monotonic() + 20
                    while cli("ls", "--json", check=False).returncode:
                        if process.poll() is not None or time.monotonic() >= deadline:
                            raise RuntimeError("Rex did not become ready")
                        try:
                            process.wait(timeout=0.5)
                        except subprocess.TimeoutExpired:
                            pass
                    yield
                except BaseException:
                    log.seek(0)
                    print(log.read(), file=sys.stderr)
                    raise
                finally:
                    process.terminate()
                    try:
                        process.wait(timeout=15)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait()
                        raise
                assert process.returncode == 0, process.returncode

        assert run(getent, "passwd", user.pw_name).stdout == run(getent, "passwd", str(user.pw_uid)).stdout
        assert run(getent, "passwd", str(user.pw_uid + 1), check=False).returncode == 2
        yield temporary, environment, socket, run, cli, server


def main(rex, tui, shell):
    with fixture(rex, shell) as (temporary, environment, socket, run, cli, server):
        def sessions():
            return json.loads(run(tui, "-S", socket, "ls", "--json").stdout)

        def layout(session):
            result = json.loads(cli("window", "ls", "--session", session, "--json").stdout)
            del result["revision"]
            return result

        command = ("--cwd", temporary, "--shell=none", "--", shell, "--noprofile", "--norc", "-i")
        with server():
            assert sessions() == []
            session = cli("new", "flake-test", *command).stdout.strip()
            cli("split", "--session", session, "--split=below", "--ratio=35", *command)
            expected = [{"id": session, "label": "flake-test"}]
            assert sessions() == expected
            before = layout(session)
            assert len(before["windows"]) == 1
            layer = before["windows"][0]["layers"][0]
            assert len(layer["blocks"]) == 2
            assert layer["layout"]["split"]["direction"] == "vertical"
            assert layer["layout"]["split"]["ratio"] == 0.65
        with server():
            assert sessions() == expected
            assert layout(session) == before
        print("PASS: rex-tui connects; session identity and split layout survive server restart")


if __name__ == "__main__":
    main(*sys.argv[1:])

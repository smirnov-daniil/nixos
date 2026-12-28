import contextlib
import os
from pathlib import Path
import pty
import select
import subprocess
import sys
import termios
import time

import pyte
from rex_fixture import fixture


def main(rex, tui, shell, bundle, helix, probe):
    with fixture(rex, shell) as (home, env, socket, _, cli, server), server(), contextlib.ExitStack() as stack:
        path = Path(home) / "editor test.txt"
        path.write_text("ORIGINAL_CONTENT\n")
        launch = ('set -e; test "$EDITOR" = "$1"; command -v kak; command -v hx; '
                  '"$EDITOR" "$2"; touch finished; unset EDITOR; exec "$3" -i')
        session = cli("new", "helix", "--cwd", home, "--shell=none", "--",
                      bundle, "-c", launch, "test", helix, str(path), probe).stdout.strip()
        master, slave = pty.openpty()
        stack.callback(os.close, master)
        stack.callback(os.close, slave)
        termios.tcsetwinsize(slave, (30, 100))
        client = stack.enter_context(subprocess.Popen(
            [tui, "-S", socket, "attach", session], stdin=slave, stdout=slave, stderr=slave,
            env=env, start_new_session=True,
        ))
        stack.callback(client.kill)
        screen = pyte.Screen(100, 30)
        stream = pyte.ByteStream(screen)

        def wait_for(condition):
            deadline = time.monotonic() + 10
            while not condition():
                if time.monotonic() >= deadline or client.poll() is not None:
                    raise RuntimeError("Unexpected Helix screen:\n" + "\n".join(screen.display))
                if select.select([master], [], [], 0.1)[0]:
                    stream.feed(os.read(master, 65536))

        wait_for(lambda: any("ORIGINAL_CONTENT" in line for line in screen.display))
        os.write(master, b"iEDITED_")
        wait_for(lambda: any("EDITED_ORIGINAL_CONTENT" in line for line in screen.display))
        os.write(master, b"\x1b")
        wait_for(lambda: any(line.strip().startswith("NOR ") for line in screen.display))
        os.write(master, b" w")
        wait_for(lambda: path.read_text() == "EDITED_ORIGINAL_CONTENT\n")
        os.write(master, b" q")
        wait_for(lambda: (Path(home) / "finished").exists())
        os.write(master, b"touch zle-ready\r")
        wait_for(lambda: (Path(home) / "zle-ready").exists())
        os.write(master, b"print EDIT_COMMAND_LINE\x18\x05")
        buffer = Path(home) / "editor-buffer"
        wait_for(lambda: buffer.exists() and buffer.read_text().rstrip() == "print EDIT_COMMAND_LINE")


if __name__ == "__main__":
    main(*sys.argv[1:])

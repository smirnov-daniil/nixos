import json
import os
import secrets
import socket
import sqlite3
import subprocess
import sys
import time
from pathlib import Path

kuma, node, script = sys.argv[1:]
client = kuma + "/lib/node_modules/uptime-kuma/node_modules/socket.io-client"
settings = json.loads(Path(os.environ["KUMA_MONITORS"]).read_text())
env = dict(os.environ, DATA_DIR=os.getcwd(), HOST="127.0.0.1", PORT=settings["port"], UPTIME_KUMA_DB_TYPE="sqlite")
with subprocess.Popen([kuma + "/bin/uptime-kuma-server"], env=env) as server:
    try:
        for i in range(120):
            if server.poll() is not None:
                raise RuntimeError("Kuma exited")
            try:
                with socket.create_connection(("127.0.0.1", int(settings["port"])), timeout=1):
                    break
            except OSError:
                time.sleep(0.5)
        else:
            raise TimeoutError("Kuma not ready")
        password = secrets.token_urlsafe(32)
        for setup in (True, False):
            data = dict(username="fixture", password=password, token="", setup=setup)
            subprocess.run([node, script, client], input=json.dumps(data).encode(), check=True, timeout=60)
        changed = Path("changed.json")
        def sync():
            changed.write_text(json.dumps(settings))
            return subprocess.run([node, script, client], input=json.dumps(data).encode(), timeout=60,
                                  env=dict(env, KUMA_MONITORS=str(changed)), capture_output=True, check=True)

        def rows():
            with sqlite3.connect("file:kuma.db?mode=ro", uri=True) as db:
                return db.execute("SELECT id, name, url, port, active, interval FROM monitor ORDER BY id").fetchall()

        initial = rows()
        assert len(initial) == 2
        with sqlite3.connect("kuma.db") as db:
            db.execute("UPDATE monitor SET interval = 600 WHERE id = ?", (initial[0][0],))
        audio = settings["checks"]["navidrome"]
        audio.update(port=15533, url="http://127.0.0.1:15533/ping", name="New label / Navidrome")
        settings["checks"]["qbittorrent"].update(port=19876, url="http://127.0.0.1:19876/")
        sync()
        updated = rows()
        assert [row[0] for row in updated] == [row[0] for row in initial]
        assert updated[0][1:] == (audio["name"], audio["url"], 15533, 1, 600)
        assert updated[1][3] == 19876
        settings["checks"]["navidrome"] = None
        sync()
        assert [row[4] for row in rows()] == [0, 1]
        settings["checks"]["navidrome"] = audio
        sync()
        assert updated == rows()
        with sqlite3.connect("kuma.db") as db:
            db.execute("UPDATE monitor SET description = NULL, name = ? WHERE id = ?", (audio["name"], updated[1][0]))
        try:
            sync()
        except subprocess.CalledProcessError as error:
            assert b"Ambiguous monitor for navidrome" in error.stderr
        else:
            raise AssertionError("Overwrote an ambiguous monitor")
        assert rows()[1][1] == audio["name"]
    finally:
        server.terminate()
        try:
            server.wait(timeout=15)
        except subprocess.TimeoutExpired:
            server.kill()

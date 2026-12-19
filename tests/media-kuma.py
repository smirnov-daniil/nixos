import json
import os
import secrets
import socket
import subprocess
import sys
import time
from pathlib import Path

kuma, node, script = sys.argv[1:]
client = kuma + "/lib/node_modules/uptime-kuma/node_modules/socket.io-client"
env = dict(os.environ, DATA_DIR=os.getcwd(), HOST="127.0.0.1", PORT="3001", UPTIME_KUMA_DB_TYPE="sqlite")
with subprocess.Popen([kuma + "/bin/uptime-kuma-server"], env=env) as server:
    try:
        for i in range(120):
            if server.poll() is not None:
                raise RuntimeError("Kuma exited")
            try:
                with socket.create_connection(("127.0.0.1", 3001), timeout=1):
                    break
            except OSError:
                time.sleep(0.5)
        else:
            raise TimeoutError("Kuma not ready")
        password = secrets.token_urlsafe(32)
        for setup in (True, False):
            data = dict(username="fixture", password=password, token="", setup=setup)
            subprocess.run([node, script, client], input=json.dumps(data).encode(), check=True, timeout=60)
        settings = json.loads(Path(env["KUMA_MONITORS"]).read_text())
        for name in ("Radarr", "qBittorrent"):
            settings["checks"][name][0] += 1
            changed = Path("changed.json")
            changed.write_text(json.dumps(settings))
            result = subprocess.run([node, script, client], input=json.dumps(data).encode(), timeout=60,
                                    env=dict(env, KUMA_MONITORS=str(changed)), capture_output=True)
            assert result.returncode != 0 and f"Monitor target mismatch for {name}".encode() in result.stderr
            settings["checks"][name][0] -= 1
    finally:
        server.terminate()
        try:
            server.wait(timeout=15)
        except subprocess.TimeoutExpired:
            server.kill()

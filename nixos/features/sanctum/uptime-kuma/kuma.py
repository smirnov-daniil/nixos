import getpass
import json
import subprocess
import sys
import warnings

warnings.simplefilter("error", getpass.GetPassWarning)
if not sys.stdin.isatty() or sys.argv[4:] not in ([], ["--setup"]):
    raise SystemExit("Run tai-kuma-monitors [--setup] in a terminal")
setup = "--setup" in sys.argv[4:]
username = input("Uptime Kuma login: ").strip()
password = getpass.getpass("Uptime Kuma password: ")
if not username or not password or (setup and password != getpass.getpass("Repeat password: ")):
    raise SystemExit("Check login and password")
token = "" if setup else getpass.getpass("2FA if enabled: ")
payload = dict(username=username, password=password, token=token, setup=setup)
sys.exit(subprocess.run(sys.argv[1:4], input=json.dumps(payload).encode()).returncode)

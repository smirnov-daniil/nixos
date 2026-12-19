import os
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def main():
    mode, apps, command, *args = sys.argv[1:]
    if mode not in ("unpackerr", "recyclarr"):
        raise ValueError("Unexpected client")
    for app in apps.split(","):
        if not app.isalnum():
            raise ValueError("Invalid app name")
        value = ET.parse(Path(os.environ["CREDENTIALS_DIRECTORY"]) / (app + ".xml")).findtext("ApiKey")
        if not value or not value.strip():
            raise ValueError(f"No API key for {app}")
        name = f"UN_{app.upper()}_0_API_KEY" if mode == "unpackerr" else f"{app.upper()}_API_KEY"
        os.environ[name] = value.strip()
    os.execv(command, [command, *args])


if __name__ == "__main__":
    main()

import json
import os
import shutil
import subprocess
import sys
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path


def fetch(url):
    with urllib.request.urlopen(url, timeout=10) as response:
        return json.load(response)


def summarize(items, jobs):
    missing = []
    preferred = []
    for item in items:
        current = item.get("current") or {}
        if current.get("tier") in (0, 1):
            missing.append(item["label"])
        if current.get("preferredAudio"):
            preferred.append(item["label"])
    added = []
    for job in jobs:
        if job.get("state") == "done" and job.get("need") == "ru":
            added.append(job["id"])
    return {"missingRussian": sorted(missing), "goblin": sorted(preferred), "added": sorted(added)}


def disk_issues(data):
    summary = data["data"]["summary"]
    if not summary:
        return ["Scrutiny нет данных"]
    issues = []
    for row in summary.values():
        device = row["device"]
        if device["device_status"] or not row.get("smart"):
            issues.append("SMART " + device.get("device_name", "диск"))
    return issues


def import_issues(app, port):
    path = Path(os.environ["CREDENTIALS_DIRECTORY"]) / (app + ".xml")
    version = "v1" if app == "lidarr" else "v3"
    request = urllib.request.Request(f"http://127.0.0.1:{port}/api/{version}/queue?pageSize=100",
                                     headers={"X-Api-Key": ET.parse(path).findtext("ApiKey")})
    rows = fetch(request)["records"]
    failed = sum(row.get("trackedDownloadState") in ("importBlocked", "importPending") and
                 row.get("trackedDownloadStatus") in ("warning", "error") for row in rows)
    return [f"{app} ошибки импорта {failed}"] if failed else []


def send(message):
    directory = Path(os.environ["CREDENTIALS_DIRECTORY"])
    cfg = json.loads((directory / "telegram").read_bytes())
    url = "https://api.telegram.org/bot" + cfg["token"] + "/sendMessage"
    data = json.dumps({"chat_id": cfg["chat_id"], "text": message}).encode()
    try:
        req = urllib.request.Request(url, data=data, headers={"Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=10) as response:
            if not json.load(response)["ok"]:
                raise RuntimeError
    except Exception:
        raise RuntimeError("Telegram delivery failed") from None


def main():
    report = Path("/var/lib/tai-media-report/status.json")
    previous = json.loads(report.read_bytes()) if report.exists() else {}
    issues = []
    state = {}
    base = "http://127.0.0.1:" + sys.argv[1] + "/api/"
    try:
        state = summarize(fetch(base + "items"), fetch(base + "downloads"))
    except (OSError, ValueError, KeyError):
        issues.append("Updaterr API")
        state = {k: previous.get(k, []) for k in ("missingRussian", "goblin", "added")}
    try:
        issues.extend(disk_issues(fetch("http://127.0.0.1:8085/api/summary")))
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        issues.append("Scrutiny API")
    for app, port in json.loads(sys.argv[3]).items():
        try:
            issues.extend(import_issues(app, port))
        except (OSError, ValueError, KeyError, TypeError, ET.ParseError):
            issues.append(app + " API")
    for service in ("jellyfin", "sonarr", "radarr", "lidarr", "prowlarr", "qbittorrent", "bazarr", "seerr",
                    "browsec-tun", "browsec-guard", "navidrome", "trackfs", "jellystat", "scrutiny", "unpackerr"):
        if subprocess.run(["systemctl", "is-active", "--quiet", service]).returncode:
            issues.append(service)
    for service in ("tai-beets", "recyclarr", "restic-backups-tai-media", "scrutiny-collector"):
        if not subprocess.run(["systemctl", "is-failed", "--quiet", service]).returncode:
            issues.append(service)
    if subprocess.run(["curl", "-q", "--silent", "--fail", "--max-time", "10", "--proxy", sys.argv[2],
                       "--output", "/dev/null", "https://www.gstatic.com/generate_204"]).returncode:
        issues.append("Browsec HTTPS")
    for path in ("/", "/srv/media"):
        usage = shutil.disk_usage(path)
        if usage.free < max(10 * 1024**3, usage.total // 10):
            issues.append("Свободное место " + path)
    state["issues"] = sorted(issues)
    new = len(set(state["added"]) - set(previous.get("added", []))) if previous else 0
    if state["issues"] != previous.get("issues", []) or new:
        message = "Tai Lung. " + (", ".join(state["issues"]) or "Проверки прошли")
        if new:
            message += f". Новых заданий с русским звуком выполнено {new}"
        print(message)
        if os.environ.get("TELEGRAM_ENABLED") == "1":
            send(message)
    temp = report.with_suffix(".tmp")
    temp.write_text(json.dumps(state, ensure_ascii=False, indent=2))
    temp.replace(report)


if __name__ == "__main__":
    main()

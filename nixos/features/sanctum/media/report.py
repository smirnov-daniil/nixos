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
    added, partial = [], []
    for job in jobs:
        if job.get("state") != "done" or job.get("need") != "ru":
            continue
        for row in job.get("results") or []:
            if row.get("ok") and not row.get("skipped") and (row.get("added") or {}).get("lang") == "ru":
                added.append(f"{job['id']}/{row['fileId']}")
        if job.get("warning"):
            partial.append(job["id"])
    return {"missingRussian": sorted(missing), "goblin": sorted(preferred),
            "added": sorted(set(added)), "partial": sorted(partial)}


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


def import_issues(app, api):
    path = Path(os.environ["CREDENTIALS_DIRECTORY"]) / (app + ".xml")
    headers = {"X-Api-Key": ET.parse(path).findtext("ApiKey")}
    page, seen, failed = 1, 0, 0
    while True:
        url = f"{api}/queue?page={page}&pageSize=100"
        result = fetch(urllib.request.Request(url, headers=headers))
        rows = result["records"]
        if result["page"] != page or (not rows and seen < result["totalRecords"]):
            raise ValueError("Invalid queue page")
        failed += sum(row.get("trackedDownloadState") in ("importBlocked", "importPending") and
                      row.get("trackedDownloadStatus") in ("warning", "error") for row in rows)
        seen += len(rows)
        if seen >= result["totalRecords"]:
            break
        page += 1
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
    report = Path(os.environ["STATE_DIRECTORY"]) / "status.json"
    previous = json.loads(report.read_bytes()) if report.exists() else {}
    issues = []
    cfg = json.loads(Path(sys.argv[1]).read_bytes())
    state = summarize([], [])
    if cfg["updaterr"]:
        base = f"http://127.0.0.1:{cfg['updaterr']}/api/"
        try:
            state = summarize(fetch(base + "items"), fetch(base + "downloads"))
        except (OSError, ValueError, KeyError):
            issues.append("Updaterr API")
            state = {k: previous.get(k, []) for k in state}
    if cfg["scrutiny"]:
        try:
            issues.extend(disk_issues(fetch(f"http://127.0.0.1:{cfg['scrutiny']}/api/summary")))
        except (OSError, ValueError, KeyError, TypeError, AttributeError):
            issues.append("Scrutiny API")
    for app, api in cfg["api"].items():
        try:
            issues.extend(import_issues(app, api))
        except (OSError, ValueError, KeyError, TypeError, ET.ParseError):
            issues.append(app + " API")
    for service in cfg["active"]:
        if subprocess.run(["systemctl", "is-active", "--quiet", service]).returncode:
            issues.append(service)
    for service in cfg["jobs"]:
        if not subprocess.run(["systemctl", "is-failed", "--quiet", service]).returncode:
            issues.append(service)
    if cfg["proxy"] and subprocess.run([
        "curl", "-q", "--silent", "--fail", "--max-time", "10", "--proxy", cfg["proxy"],
        "--output", "/dev/null", "https://www.gstatic.com/generate_204"
    ]).returncode:
        issues.append("Media proxy HTTPS")
    for path in ("/", cfg["mediaDir"]):
        usage = shutil.disk_usage(path)
        if usage.free < max(10 * 1024**3, usage.total // 10):
            issues.append("Свободное место " + path)
    state["issues"] = sorted(issues)
    new = len(set(state["added"]) - set(previous.get("added", []))) if previous else 0
    partial = len(set(state["partial"]) - set(previous.get("partial", []))) if previous else 0
    if state["issues"] != previous.get("issues", []) or new or partial:
        message = cfg["displayName"] + ". " + (", ".join(state["issues"]) or "Проверки прошли")
        if new:
            message += f". Добавлено русских дорожек {new}"
        if partial:
            message += f". Заданий с пропусками {partial}"
        print(message)
        if os.environ.get("TELEGRAM_ENABLED") == "1":
            send(message)
    temp = report.with_suffix(".tmp")
    temp.write_text(json.dumps(state, ensure_ascii=False, indent=2))
    temp.replace(report)


if __name__ == "__main__":
    main()

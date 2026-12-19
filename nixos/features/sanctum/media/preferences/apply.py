import io
import json
import os
import re
import sqlite3
import sys
import tempfile
import xml.etree.ElementTree as ET
import zipfile
from contextlib import closing, contextmanager
from pathlib import Path


def replace(path, data):
    if path.is_symlink():
        raise ValueError("unexpected symlink")
    if path.exists() and path.read_bytes() == data:
        return
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as handle:
        temp = Path(handle.name)
        try:
            handle.write(data)
            handle.flush()
            os.fsync(handle.fileno())
            if path.exists():
                temp.chmod(path.stat().st_mode & 0o777)
            temp.replace(path)
        finally:
            temp.unlink(missing_ok=True)


@contextmanager
def database(path):
    with closing(sqlite3.connect(f"file:{path}?mode=rw", uri=True, timeout=15)) as db:
        with db:
            db.execute("BEGIN IMMEDIATE")
            yield db


def fields(root, values):
    for key, value in values.items():
        node = root.find(key)
        if node is None:
            node = ET.SubElement(root, key)
        node.text = value


@contextmanager
def xml(path, tag=None):
    if tag and not path.exists():
        root = ET.Element(tag)
    else:
        root = ET.parse(path, parser=ET.XMLParser(target=ET.TreeBuilder(insert_comments=True))).getroot()
    before = ET.tostring(root)
    yield root
    if ET.tostring(root) != before:
        replace(path, ET.tostring(root, encoding="utf-8", xml_declaration=True))


def jellyfin(cfg):
    locale = {"PreferredMetadataLanguage": cfg["language"], "MetadataCountryCode": cfg["country"]}
    with xml(Path("config/system.xml")) as root:
        fields(root, {**locale, "UICulture": cfg["language"]})
    with xml(Path("config/branding.xml"), "BrandingOptions") as root:
        fields(root, {"CustomCss": Path(cfg["css"]).read_text()})
    for path in Path("data/root/default").glob("*/options.xml"):
        with xml(path) as root:
            fields(root, locale)
            if path.parent.name in cfg["internetLibraries"]:
                fields(root, {"EnableInternetProviders": "true", "EnableEmbeddedTitles": "false"})
    plugins = Path("data/plugins")
    for plugin in cfg["plugins"]:
        folder = plugins / plugin["directory"]
        folder.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(plugin["archive"]) as archive:
            for name in archive.namelist():
                if Path(name).name != name:
                    raise ValueError("unexpected plugin layout")
                replace(folder / name, archive.read(name))
    injector = plugins / "configurations/Jellyfin.Plugin.JavaScriptInjector.xml"
    injector.parent.mkdir(exist_ok=True)
    url = cfg["kefin"]["kefinTweaksRoot"] + "kefinTweaks-plugin.js"
    scripts = {
        "KefinTweaks-Config": "window.KefinTweaksConfig = " + json.dumps(cfg["kefin"]) + ";",
        "KefinTweaks": '(()=>{const s=document.createElement("script");s.src=' + json.dumps(url)
        + ';s.async=true;document.head.appendChild(s)})();',
    }
    with xml(injector, "PluginConfiguration") as root:
        entries = root.find("CustomJavaScripts")
        if entries is None:
            entries = ET.SubElement(root, "CustomJavaScripts")
        for name, script in scripts.items():
            entry = next((e for e in entries if e.findtext("Name") == name), None)
            if entry is None:
                entry = ET.SubElement(entries, "CustomJavaScriptEntry")
            fields(entry, {"Name": name, "Script": script, "Enabled": "true", "RequiresAuthentication": "false"})
    with database("data/data/jellyfin.db") as db:
        db.execute("""UPDATE Users SET AudioLanguagePreference=?, PlayDefaultAudioTrack=?
                      WHERE NULLIF(AudioLanguagePreference, '') IS NULL""",
                   (cfg["audio"], cfg["playDefaultAudioTrack"]))
        db.execute("""UPDATE Users SET SubtitleLanguagePreference=?
                      WHERE NULLIF(SubtitleLanguagePreference, '') IS NULL""", (cfg["subtitles"],))


def radarr(cfg):
    with database("radarr.db") as db:
        db.executemany("UPDATE QualityProfiles SET Language=? WHERE Name=? AND Language IS NOT ?",
                       [(cfg["language"], name, cfg["language"]) for name in cfg["profiles"]])


def sonarr(cfg):
    spec = [{"type": "LanguageSpecification", "body": {"value": cfg["language"], "exceptLanguage": False,
             "name": "Russian", "negate": False, "required": False}}]
    with database("sonarr.db") as db:
        row = db.execute("SELECT Id,Specifications FROM CustomFormats WHERE Name=?", (cfg["format"],)).fetchone()
        if row:
            key = row[0]
            if json.loads(row[1]) != spec:
                db.execute("UPDATE CustomFormats SET Specifications=? WHERE Id=?", (json.dumps(spec), key))
        else:
            key = db.execute("""INSERT INTO CustomFormats (Name,Specifications,IncludeCustomFormatWhenRenaming)
                                VALUES (?,?,0)""", (cfg["format"], json.dumps(spec))).lastrowid
        for profile, name, raw in db.execute("SELECT Id,Name,FormatItems FROM QualityProfiles").fetchall():
            if name not in cfg["profiles"]:
                continue
            formats = json.loads(raw or "[]")
            entry = next((f for f in formats if f["format"] == key), None)
            if entry is None:
                formats.append({"format": key, "score": cfg["score"]})
            elif entry["score"] != cfg["score"]:
                entry["score"] = cfg["score"]
            else:
                continue
            db.execute("UPDATE QualityProfiles SET FormatItems=? WHERE Id=?", (json.dumps(formats), profile))


def prowlarr(cfg):
    with database("prowlarr.db") as db:
        proxies = db.execute("SELECT Tags FROM IndexerProxies WHERE Implementation=?",
                             (cfg["implementation"],)).fetchall()
        shared = json.loads(proxies[0][0] or "[]") if len(proxies) == 1 else []
        if len(shared) != 1 or not db.execute("SELECT 1 FROM Tags WHERE Id=?", shared).fetchone():
            print("Expected one FlareSolverr proxy with one existing tag, skipping indexers", file=sys.stderr)
            return
        indexers = db.execute("SELECT Id,Name,Tags FROM Indexers").fetchall()
        for token in cfg["indexers"]:
            matches = [(key, raw) for key, name, raw in indexers if token.casefold() in re.findall(r"[^\W_]+", name.casefold())]
            if len(matches) != 1:
                print(f"Expected one indexer for {token}, skipping", file=sys.stderr)
                continue
            key, raw = matches[0]
            tags = json.loads(raw or "[]")
            if shared[0] not in tags:
                db.execute("UPDATE Indexers SET Tags=? WHERE Id=?", (json.dumps(tags + shared), key))


def seerr(cfg):
    path = Path("settings.json")
    data = json.loads(path.read_bytes())
    original = json.dumps(data)
    data["main"]["locale"] = cfg["locale"]
    data.setdefault("network", {}).setdefault("proxy", {})["enabled"] = cfg["proxy"]
    if json.dumps(data) != original:
        replace(path, (json.dumps(data, ensure_ascii=False, indent=2) + "\n").encode())


def bazarr(cfg):
    from ruamel.yaml import YAML

    path = Path("config/config.yaml")
    yaml = YAML()
    yaml.preserve_quotes = True
    data = yaml.load(path)
    items = [{"id": 1, "language": cfg["language"], "forced": "False", "hi": "False",
              "audio_exclude": "False", "audio_only_include": "False"}]
    with database("db/bazarr.db") as db:
        db.execute("UPDATE table_settings_languages SET enabled=1 WHERE code2=? AND enabled IS NOT 1", (cfg["language"],))
        row = db.execute("SELECT profileId,items FROM table_languages_profiles WHERE name=?", (cfg["profile"],)).fetchone()
        if row:
            key = row[0]
            if json.loads(row[1]) != items:
                db.execute("UPDATE table_languages_profiles SET items=? WHERE profileId=?", (json.dumps(items), key))
        else:
            key = db.execute("""INSERT INTO table_languages_profiles (name,items,mustContain,mustNotContain)
                                VALUES (?,?,'[]','[]')""", (cfg["profile"], json.dumps(items))).lastrowid
        for table in ("table_movies", "table_shows"):
            db.execute(f"UPDATE {table} SET profileId=? WHERE profileId IS NULL", (key,))
        general = data["general"]
        settings = {**cfg["general"], "movie_default_profile": key, "serie_default_profile": key}
        if any(general.get(k) != v for k, v in settings.items()):
            general.update(settings)
            output = io.StringIO()
            yaml.dump(data, output)
            replace(path, output.getvalue().encode())


if __name__ == "__main__":
    app, state, config = sys.argv[1:]
    actions = {fn.__name__: fn for fn in (jellyfin, sonarr, radarr, prowlarr, seerr, bazarr)}
    try:
        os.chdir(state)
        actions[app](json.loads(Path(config).read_bytes()))
    except Exception as error:
        sys.exit(f"{app} preferences failed: {type(error).__name__}")

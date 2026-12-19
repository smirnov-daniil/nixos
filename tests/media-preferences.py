import json
import sqlite3
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

from ruamel.yaml import YAML

handlers, configs = [json.loads(Path(path).read_text()) for path in sys.argv[1:]]


def file(name, content):
    path = Path(name)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content)
    return path


def database(name, sql):
    path = Path(name)
    path.parent.mkdir(parents=True, exist_ok=True)
    con = sqlite3.connect(path)
    con.executescript(sql)
    return con


def apply(app):
    subprocess.run([sys.executable, "-I", "-B", handlers[app], app, app, configs[app]], check=True)


system = file("jellyfin/config/system.xml", "<ServerConfiguration><Other>keep</Other></ServerConfiguration>")
movie = file("jellyfin/data/root/default/Movies/options.xml", "<LibraryOptions/>")
music = file("jellyfin/data/root/default/Music/options.xml", "<LibraryOptions><EnableInternetProviders>false</EnableInternetProviders></LibraryOptions>")
injector = file("jellyfin/data/plugins/configurations/Jellyfin.Plugin.JavaScriptInjector.xml",
                "<PluginConfiguration><CustomJavaScripts><CustomJavaScriptEntry><Name>other</Name></CustomJavaScriptEntry></CustomJavaScripts></PluginConfiguration>")
jf = database("jellyfin/data/data/jellyfin.db", """
CREATE TABLE Users(AudioLanguagePreference TEXT,SubtitleLanguagePreference TEXT,PlayDefaultAudioTrack INTEGER,Other TEXT);
INSERT INTO Users VALUES(NULL,'eng',1,'keep'),('jpn','eng',1,'personal'),('fra',NULL,1,'missing'),(NULL,NULL,1,'new');
""")
lidarr = database("lidarr/lidarr.db", """
CREATE TABLE QualityProfiles(Id INTEGER PRIMARY KEY,Name TEXT,Items TEXT,Cutoff INTEGER);
INSERT INTO QualityProfiles VALUES
(1,'Any','[{"id":1004,"allowed":true,"items":[{"quality":6,"allowed":true},{"quality":7,"allowed":true},{"quality":21,"allowed":true}]},{"quality":2,"allowed":true}]',1004),
(2,'Custom','[{"quality":6,"allowed":true},{"quality":2,"allowed":true}]',2),
(3,'Lossless','[{"quality":6,"allowed":true},{"quality":2,"allowed":true},{"id":10,"allowed":true,"items":[{"quality":21,"allowed":true}]}]',10);
""")
radarr = database("radarr/radarr.db", """
CREATE TABLE QualityProfiles(Name TEXT, Language INTEGER);
INSERT INTO QualityProfiles VALUES('Any',1),('Test profile',2),('Custom',3);
""")
sonarr = database("sonarr/sonarr.db", """
CREATE TABLE CustomFormats(Id INTEGER PRIMARY KEY,Name TEXT,Specifications TEXT,IncludeCustomFormatWhenRenaming INTEGER);
CREATE TABLE QualityProfiles(Id INTEGER PRIMARY KEY,Name TEXT,FormatItems TEXT);
INSERT INTO CustomFormats VALUES (3,'other','[]',1);
INSERT INTO QualityProfiles VALUES(1,'Any','[{"format":3,"score":15}]'),(2,'Test profile','[]'),(3,'Custom','[]');
""")
prowlarr = database("prowlarr/prowlarr.db", """
CREATE TABLE IndexerProxies(Id INTEGER,Implementation TEXT,Tags TEXT);
CREATE TABLE Indexers(Id INTEGER,Name TEXT,Tags TEXT);
CREATE TABLE Tags(Id INTEGER);
INSERT INTO Tags VALUES(9);
INSERT INTO IndexerProxies VALUES(12,'FlareSolverr','[9]');
INSERT INTO Indexers VALUES(42,'RuTracker.org','[7]'),(3,'NoNaMe ClubL','[]'),(1,'other','[]');
""")
bazarr = database("bazarr/db/bazarr.db", """
CREATE TABLE table_languages_profiles(profileId INTEGER PRIMARY KEY,name TEXT,items TEXT,mustContain TEXT,mustNotContain TEXT);
INSERT INTO table_languages_profiles VALUES (1,'other','[]','[]','[]');
CREATE TABLE table_settings_languages(code2 TEXT,enabled INTEGER);
INSERT INTO table_settings_languages VALUES ('ru',0);
CREATE TABLE table_movies(profileId INTEGER);
CREATE TABLE table_shows(profileId INTEGER);
INSERT INTO table_movies VALUES (1),(NULL);
INSERT INTO table_shows VALUES (NULL);
""")
baz = file("bazarr/config/config.yaml", "general:\n  other: keep\n  enabled_providers: []\n")
seerr = file("seerr/settings.json", '{"main":{"locale":"en"},"network":{"proxy":{"enabled":true,"other":"keep"}}}')
for app in configs:
    apply(app)
    snapshot = {p: p.stat().st_mtime_ns for p in Path(app).rglob("*") if p.is_file()}
    apply(app)
    assert snapshot == {p: p.stat().st_mtime_ns for p in Path(app).rglob("*") if p.is_file()}, app

assert jf.execute("SELECT * FROM Users ORDER BY rowid").fetchall() == [
    ("rus", "eng", 0, "keep"), ("jpn", "eng", 1, "personal"), ("fra", "rus", 1, "missing"), ("rus", "rus", 0, "new")]
assert ET.parse(system).findtext("UICulture") == "ru" and ET.parse(system).findtext("Other") == "keep"
assert ET.parse(movie).findtext("EnableInternetProviders") == "true"
assert ET.parse(music).findtext("EnableInternetProviders") == "false"
assert ET.parse(music).findtext("PreferredMetadataLanguage") == "ru"
assert "--nf-red" in ET.parse("jellyfin/config/branding.xml").findtext("CustomCss")
plugins = list(Path("jellyfin/data/plugins").glob("*/*.dll"))
assert len(plugins) == 5
assert {"IntroSkipper.dll", "Jellyfin.Plugin.JellyfinEnhanced.dll"} <= {p.name for p in plugins}
entries = ET.parse(injector).findall(".//CustomJavaScriptEntry")
assert [x.findtext("Name") for x in entries] == ["other", "KefinTweaks-Config", "KefinTweaks"]
scripts = json.loads(entries[1].findtext("Script").split(" = ")[1][:-1])["scripts"]
assert {key for key, enabled in scripts.items() if enabled} == {"headerTabs", "watchlist", "search"}
items, cutoff = lidarr.execute("SELECT Items,Cutoff FROM QualityProfiles WHERE Id=1").fetchone()
items = json.loads(items)
assert cutoff == items[0]["id"] == 1004 and [i["quality"] for i in items[0]["items"]] == [6, 7, 21]
assert items[1]["quality"] == 2
lossless = json.loads(lidarr.execute("SELECT Items FROM QualityProfiles WHERE Id=3").fetchone()[0])
assert [i.get("quality", i.get("id")) for i in lossless] == [2, 6, 10]
assert json.loads(lidarr.execute("SELECT Items FROM QualityProfiles WHERE Id=2").fetchone()[0])[0]["quality"] == 6
assert radarr.execute("SELECT Language FROM QualityProfiles ORDER BY rowid").fetchall() == [(11,), (11,), (3,)]
assert sonarr.execute("SELECT count(*) FROM CustomFormats").fetchone() == (2,)
assert [json.loads(row[0]) for row in sonarr.execute("SELECT FormatItems FROM QualityProfiles ORDER BY Id")] == [
    [{"format": 3, "score": 15}, {"format": 4, "score": 100}], [{"format": 4, "score": 100}], []]
assert json.loads(prowlarr.execute("SELECT Tags FROM IndexerProxies").fetchone()[0]) == [9]
assert [json.loads(row[0]) for row in prowlarr.execute("SELECT Tags FROM Indexers ORDER BY Id")] == [[], [9], [7, 9]]
assert bazarr.execute("SELECT enabled FROM table_settings_languages").fetchone() == (1,)
assert bazarr.execute("SELECT profileId FROM table_movies ORDER BY profileId").fetchall() == [(1,), (2,)]
assert bazarr.execute("SELECT profileId FROM table_shows").fetchone() == (2,)
general = YAML().load(baz)["general"]
assert general["other"] == "keep" and general["movie_default_profile"] == general["serie_default_profile"] == 2
assert general["subfolder"] == "current" and general["single_language"] is False
assert json.loads(seerr.read_text()) == {"main": {"locale": "ru"}, "network": {"proxy": {"enabled": False, "other": "keep"}}}
with prowlarr:
    prowlarr.execute("UPDATE Indexers SET Tags='[]'")
    prowlarr.execute("INSERT INTO Indexers VALUES(2,'RuTracker copy','[]')")
    prowlarr.execute("UPDATE Indexers SET Name='notnoname' WHERE Id=3")
apply("prowlarr")
assert prowlarr.execute("SELECT count(*) FROM Indexers WHERE Tags!='[]'").fetchone() == (0,)
with prowlarr:
    prowlarr.execute("DELETE FROM Indexers WHERE Id=2")
    prowlarr.execute("DELETE FROM Tags")
apply("prowlarr")
assert prowlarr.execute("SELECT count(*) FROM Indexers WHERE Tags!='[]'").fetchone() == (0,)

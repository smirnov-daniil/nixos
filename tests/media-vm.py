import json
from datetime import timedelta


def wait_for_stack():
    machine.wait_for_unit(setup, timeout=timedelta(seconds=90))
    machine.wait_for_unit("multi-user.target", timeout=timedelta(seconds=360))
    machine.succeed(
        "systemctl --failed --no-legend | tee /tmp/failed; test ! -s /tmp/failed"
    )
    for service, port in services.items():
        machine.wait_for_unit(f"{service}.service", timeout=timedelta(seconds=60))
        machine.wait_for_open_port(port, timeout=timedelta(seconds=60))
        machine.succeed(f"test $(stat -c %a:%U {state}/{service}) = 700:{service}")
    machine.fail("journalctl -qb -u lidarr.service --no-pager --grep=MetadataProfileInUseException")
    machine.wait_for_unit("jellystat.service", timeout=timedelta(seconds=60))
    machine.wait_for_open_port(layout["jellystat"], timeout=timedelta(seconds=60))
    machine.succeed(f"runuser -u jellystat -- psql -p {layout['postgres']} -tAc 'SELECT current_user' | grep -Fxq jellystat")


def verify_music():
    machine.succeed(f"cd {media}/music && sha256sum -c /root/checksums")
    machine.succeed(f"test {media}/music/fixture.wav -ef {torrent}/music/fixture.wav")


with subtest("Initialize using synthetic SOPS data and a dedicated Btrfs disk"):
    machine.start(allow_reboot=True)
    machine.wait_for_unit("sops-install-secrets.service", timeout=timedelta(seconds=90))
    layout = json.loads(machine.succeed("cat /etc/fixture-layout.json"))
    media, state = layout["mediaDir"], layout["stateDir"]
    setup, torrent, services = layout["setup"], layout["torrent"], layout["ports"]
    wait_for_stack()
    page = machine.succeed(f"curl -fsS http://127.0.0.1:{services['jellyfin']}/web/index.html")
    assert "</head>" in page and "skip-intro-button.js" not in page
    machine.succeed("python /etc/media-api.py initialize")
    machine.succeed("test $(sysctl -n fs.protected_hardlinks) = 1")
    for service, path in [
        ("qbittorrent", f"{state}/qbittorrent/qBittorrent/downloads"),
        ("qbittorrent", f"{media}/music"),
        ("jellyfin", torrent),
    ]:
        machine.succeed(
            f"pid=$(systemctl show -p MainPID --value {service}); nsenter -t $pid -m -- runuser -u {service} -- test ! -x {path}"
        )

with subtest("Download a private fixture via loopback, then link it as Lidarr"):
    machine.succeed("cd /tmp && python /etc/media-api.py download", timeout=timedelta(seconds=55))
    source = f"{torrent}/music/fixture.wav"
    machine.succeed(f"test $(stat -c %a:%U:%g {source}) = 664:qbittorrent:987")
    machine.succeed(f"runuser -u lidarr -- ln {source} {media}/music/")
    machine.succeed(f"test $(stat -c %h {source}) = 2")
    machine.succeed(
        f"cd {media}/music && printf artwork > cover.jpg && sha256sum fixture.wav cover.jpg > /root/checksums"
    )
    for service, category in [("sonarr", "tv"), ("radarr", "movies")]:
        path = f"{torrent}/{category}/example.mkv"
        machine.succeed(
            f"runuser -u qbittorrent -- sh -c 'umask 002; echo data > {path}'"
        )
        machine.succeed(f"runuser -u {service} -- ln {path} {media}/{category}/")
        machine.succeed(f"test {path} -ef {media}/{category}/example.mkv")
    machine.succeed("python /etc/media-api.py seed")

with subtest("Reboot with the same accounts, downloads and application data"):
    machine.reboot()
    wait_for_stack()
    verify_music()
    machine.succeed("python /etc/media-api.py seed")
    machine.succeed("test ! -e /srv/qbittorrent")
    machine.fail("command -v tai-lung-media")

with subtest("Reject nested subvolumes, absent disks and wrong subvolumes"):
    machine.succeed(
        f"systemctl stop {setup} && mv {torrent}/temp {torrent}/old-temp && btrfs subvolume create {torrent}/temp"
    )
    machine.fail(f"systemctl start {setup}")
    machine.succeed(
        f"mv {torrent}/temp {torrent}/nested && mv {torrent}/old-temp {torrent}/temp && systemctl reset-failed && systemctl start {setup}"
    )
    verify_music()
    machine.succeed(f"systemctl stop {setup} && umount {media}")
    machine.fail("systemctl start qbittorrent")
    machine.succeed(f"test ! -e {media}/downloads && test ! -e {media}/music")
    machine.succeed(f"btrfs subvolume create /mnt/data/wrong && mount -t btrfs -o subvol=wrong /dev/vdb {media}")
    machine.fail(f"systemctl start {setup}")
    machine.succeed(
        f"test ! -e {media}/downloads && umount {media} && mount -t btrfs -o subvol={layout['subvolume']} /dev/vdb {media} && systemctl reset-failed"
    )
    verify_music()

with subtest("Start Tai Lung on its own application data without legacy mounts"):
    machine.succeed("python /etc/media-api.py application-settings")
    machine.succeed(
        f"install -m 0400 /etc/fixture-webui {state}/.qbittorrent-webui && chmod 2755 {media}/music && install -d -o lidarr -g media -m 2775 {media}/music/artist"
    )
    machine.fail(f"systemctl start {setup}")
    machine.succeed("systemctl reset-failed")
    machine.succeed(
        "/run/booted-system/specialisation/tai-lung/bin/switch-to-configuration test",
        timeout=timedelta(seconds=360),
    )
    machine.fail("command -v tai-lung-media")
    machine.succeed("systemctl start lidarr && ! systemctl is-active lidarr")
    machine.succeed(
        f"install -m 0600 /dev/null {state}/.enabled && mv {state}/lidarr/lidarr.db {state}/saved.db"
    )
    machine.fail(f"systemctl start {setup}")
    machine.succeed(
        f"mv {state}/saved.db {state}/lidarr/lidarr.db && mv {state}/.qbittorrent-webui {state}/saved-webui"
    )
    machine.fail(f"systemctl start {setup}")
    machine.succeed(
        f"mv {state}/saved-webui {state}/.qbittorrent-webui && systemctl reset-failed && systemctl start "
        + " ".join([*services, "jellystat"]),
        timeout=timedelta(seconds=300),
    )
    wait_for_stack()
    verify_music()
    machine.succeed("python /etc/media-api.py seed")
    machine.succeed("test ! -e /srv/qbittorrent")
    page = machine.succeed(f"curl -fsS http://127.0.0.1:{services['jellyfin']}/web/index.html")
    assert "skip-intro-button.js" in page
    machine.succeed("python /etc/media-api.py plugins")
    for unit in ("jellyfin-api-key", "lidarr-config", "seerr-setup"):
        machine.fail(f"systemctl is-active {unit}")
    machine.succeed(
        f"pid=$(systemctl show -p MainPID --value jellyfin); nsenter -t $pid -m -- test /srv/jellyfin/data -ef {state}/jellyfin/data"
    )

with subtest("Block a live switch that would invalidate saved connections"):
    before = machine.succeed("systemctl show -p MainPID --value radarr")
    code, message = machine.execute(
        "/run/booted-system/specialisation/incompatible/bin/switch-to-configuration test 2>&1",
        timeout=timedelta(seconds=30),
    )
    assert code != 0 and "sanctum.media.savedConnections.radarr" in message, message
    assert machine.succeed("systemctl show -p MainPID --value radarr") == before
    machine.succeed("python /etc/media-api.py seed")


with subtest("Import within each service mount namespace and preserve the queue"):
    machine.succeed(f"test $(stat -c %a {media}/music) = 2755")
    machine.succeed(f"mkdir -p /srv/lidarr /srv/qbittorrent {media}/torrent")
    machine.succeed("systemctl restart " + " ".join(services), timeout=timedelta(seconds=300))
    wait_for_stack()
    machine.succeed("python /etc/media-api.py plugins")
    for name in services:
        ns = f"pid=$(systemctl show -p MainPID --value {name}); nsenter -t $pid -m --"
        machine.succeed(f"{ns} findmnt -rn -o VFS-OPTIONS -T /mnt/data/{layout['subvolume']}/music | grep -qw ro")
        for path in ("/srv/lidarr", "/srv/qbittorrent", f"{media}/torrent"):
            machine.succeed(f"{ns} runuser -u {name} -- test ! -x {path}")

    def as_service(name):
        return f"pid=$(systemctl show -p MainPID --value {name}); nsenter -t $pid -m -- runuser -u {name} --"

    machine.fail(f"{as_service('lidarr')} mkdir {media}/music/new-artist")
    for name, category in (("lidarr", "music"), ("sonarr", "tv"), ("radarr", "movies")):
        source = f"{torrent}/{category}/fixture.wav"
        if category != "music":
            machine.succeed(
                f"{as_service('qbittorrent')} sh -c 'umask 002; echo data > {source}'"
            )
        library = "music/artist" if category == "music" else category
        target = f"{media}/{library}/new-import.wav"
        machine.succeed(f"{as_service(name)} ln {source} {target}")
        machine.succeed(f"test {source} -ef {target}")
        for other in {"music/artist", "movies", "tv"} - {library}:
            machine.fail(f"{as_service(name)} touch {media}/{other}/forbidden")
    for category in ("movies", "tv"):
        machine.succeed(f"{as_service('bazarr')} touch {media}/{category}/new.srt")
    for name in ("bazarr", "qbittorrent", "jellyfin", "seerr", "prowlarr"):
        machine.fail(f"{as_service(name)} touch {media}/music/artist/forbidden")
    machine.succeed("systemctl restart qbittorrent")
    machine.wait_for_open_port(services["qbittorrent"])
    machine.wait_until_succeeds("python /etc/media-api.py seed", timeout=timedelta(seconds=45))
    verify_music()
    machine.succeed(f"systemctl stop {setup} && mv {state}/.enabled {state}/disabled")
    machine.succeed("systemctl start lidarr && ! systemctl is-active lidarr")

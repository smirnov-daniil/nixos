state = "/var/lib/sanctum-media"
media = "/srv/media"
torrent = f"{media}/downloads/torrent"
setup = "nixflix-setup-dirs.service"
services = {
    "sonarr": 8989,
    "radarr": 7878,
    "lidarr": 8686,
    "prowlarr": 9696,
    "qbittorrent": 8888,
    "jellyfin": 8096,
    "seerr": 5055,
    "bazarr": 6767,
}


def wait_for_stack():
    machine.wait_for_unit(setup, timeout=90)
    machine.wait_for_unit("multi-user.target", timeout=360)
    machine.succeed(
        "systemctl --failed --no-legend | tee /tmp/failed; test ! -s /tmp/failed"
    )
    for service, port in services.items():
        machine.wait_for_unit(f"{service}.service", timeout=60)
        machine.wait_for_open_port(port, timeout=60)
        machine.succeed(f"test $(stat -c %a:%U {state}/{service}) = 700:{service}")


def verify_music():
    machine.succeed(f"cd {media}/music && sha256sum -c /root/checksums")
    machine.succeed(f"test {media}/music/fixture.wav -ef {torrent}/music/fixture.wav")


def switch(mode):
    machine.succeed(
        f"/run/booted-system/specialisation/{mode}/bin/switch-to-configuration test",
        timeout=360,
    )
    wait_for_stack()
    verify_music()


with subtest("Initialize using synthetic SOPS data and a dedicated Btrfs disk"):
    machine.start(allow_reboot=True)
    machine.wait_for_unit("sops-install-secrets.service", timeout=90)
    wait_for_stack()
    machine.succeed(
        "curl -fsS http://127.0.0.1:8096/web/index.html | grep -q skip-intro-button.js"
    )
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
    machine.succeed("cd /tmp && python /etc/media-api.py download", timeout=55)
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

with subtest("Repeat fresh startup, then adopt without API reconciliation"):
    machine.reboot()
    wait_for_stack()
    verify_music()
    machine.succeed("python /etc/media-api.py seed")
    machine.succeed(
        f"systemctl stop {setup} && cd {state} && mv .fresh-approved .restore-verified"
    )
    switch("adopt")
    machine.succeed("python /etc/media-api.py seed")
    for unit in ("jellyfin-api-key", "lidarr-config", "seerr-setup"):
        machine.fail(f"systemctl is-active {unit}")

with subtest(
    "Preserve the old client for rollback and start an empty client with existing libraries"
):
    machine.succeed(
        f"systemctl stop {setup} && cd {state} && mv qbittorrent saved-client && install -m 0600 /dev/null .download-policy-verified"
    )
    switch("managed")
    machine.succeed("python /etc/media-api.py empty")
    machine.succeed(f"test -d {state}/saved-client/qBittorrent/data/BT_backup")
    machine.succeed("systemctl is-active lidarr-downloadclients")
    machine.fail("systemctl is-active radarr-downloadclients")

with subtest(
    "Fail closed on conflicting approvals, nested subvolumes, absent or wrong disks"
):
    machine.succeed(
        f"systemctl stop {setup} && mv {state}/lidarr/lidarr.db {state}/saved.db"
    )
    machine.fail(f"systemctl start {setup}")
    machine.succeed(
        f"mv {state}/saved.db {state}/lidarr/lidarr.db && touch {state}/.fresh-approved"
    )
    machine.fail(f"systemctl start {setup}")
    machine.succeed(
        f"rm {state}/.fresh-approved && mv {torrent}/temp {torrent}/old-temp && btrfs subvolume create {torrent}/temp"
    )
    machine.fail(f"systemctl start {setup}")
    machine.succeed(
        f"mv {torrent}/temp {torrent}/nested && mv {torrent}/old-temp {torrent}/temp && systemctl reset-failed && systemctl start {setup}"
    )
    verify_music()
    machine.succeed(f"systemctl stop {setup} && umount {media}")
    machine.fail("systemctl start qbittorrent")
    machine.succeed(f"test ! -e {media}/downloads && test ! -e {media}/music")
    machine.succeed(f"mount -t btrfs -o subvol=qbittorrent /dev/vdb {media}")
    machine.fail(f"systemctl start {setup}")
    machine.succeed(
        f"test ! -e {media}/downloads && umount {media} && mount -t btrfs -o subvol=media /dev/vdb {media} && systemctl reset-failed && systemctl start {setup}"
    )
    verify_music()

with subtest("Return to the saved client without touching the downloaded files"):
    machine.succeed(
        f"systemctl stop {setup} && cd {state} && mv qbittorrent empty-client && mv saved-client qbittorrent && rm .download-policy-verified"
    )
    switch("adopt")
    machine.succeed("python /etc/media-api.py seed")

with subtest(
    "Stage the seven existing applications like Tai Lung, without reusing resume data"
):
    machine.succeed(f"systemctl stop {setup}")
    for name in ("sonarr", "radarr", "jellyfin", "prowlarr", "bazarr"):
        machine.succeed(
            f"btrfs subvolume create /mnt/data/{name} && mkdir /srv/{name} && mount -t btrfs -o subvol={name} /dev/vdb /srv/{name}"
        )
    machine.succeed(
        f"mkdir /srv/lidarr && mv {torrent} {media}/torrent && rmdir {media}/downloads && mkdir -p /var/lib/private/jellyseerr/config && ln -s private/jellyseerr /var/lib/jellyseerr"
    )
    for name in services:
        target = (
            "/var/lib/private/jellyseerr/config" if name == "seerr" else f"/srv/{name}"
        )
        machine.succeed(f"cp -a {state}/{name}/. {target}/")
        if name in ("prowlarr", "seerr"):
            machine.succeed(
                f"find {target} -user {name} -exec chown -h 65534:65534 {{}} +"
            )
    machine.succeed("python /etc/media-api.py native")
    machine.succeed(
        f"chmod 2755 {media}/music && install -d -o lidarr -g media -m 2775 {media}/music/artist"
    )
    machine.succeed(
        "cd /srv && mkdir -p qbittorrent/qBittorrent/downloads/music && "
        "printf unimported > media/torrent/music/unimported.wav && "
        "printf tagged > qbittorrent/qBittorrent/downloads/music/tagged.flac && "
        "sha256sum media/torrent/music/unimported.wav qbittorrent/qBittorrent/downloads/music/tagged.flac > /root/old-downloads"
    )
    machine.succeed(
        f"mv {state} /var/lib/previous-stack && cd /srv && sha256sum sonarr/sonarr.db radarr/radarr.db lidarr/lidarr.db prowlarr/prowlarr.db bazarr/db/bazarr.db jellyfin/data/data/jellyfin.db /var/lib/private/jellyseerr/config/db/db.sqlite3 qbittorrent/qBittorrent/config/qBittorrent.conf > /root/original-state"
    )
    machine.succeed(
        "/run/booted-system/specialisation/cutover/bin/switch-to-configuration test",
        timeout=360,
    )
    for name in services:
        machine.fail(f"systemctl is-active {name}")
    machine.succeed("systemctl start lidarr && ! systemctl is-active lidarr")
    machine.fail("tai-lung-media start")
    machine.succeed("mv /srv/lidarr/lidarr.db /srv/lidarr/saved")
    machine.fail("tai-lung-media prepare")
    machine.succeed(
        "mv /srv/lidarr/saved /srv/lidarr/lidarr.db && ln -s /srv/media/music /srv/lidarr/external"
    )
    machine.fail("tai-lung-media prepare")
    machine.succeed("unlink /srv/lidarr/external && test ! -e /srv/media/downloads")
    machine.succeed("tai-lung-media prepare")
    machine.fail("tai-lung-media prepare")
    machine.succeed(f"mv {state}/lidarr/lidarr.db {state}/saved.db")
    machine.fail("tai-lung-media start")
    machine.succeed(
        f"test ! -e {state}/.enabled && mv {state}/saved.db {state}/lidarr/lidarr.db && systemctl reset-failed"
    )
    machine.succeed("tai-lung-media start", timeout=300)
    wait_for_stack()
    machine.succeed("python /etc/media-api.py empty")
    for name in services:
        ns = f"pid=$(systemctl show -p MainPID --value {name}); nsenter -t $pid -m --"
        machine.succeed(
            f"systemctl cat {name} | grep -Fx IPAddressDeny=any && systemctl cat {name} | grep -Fx IPAddressAllow=localhost"
        )
        for path in (media, "/mnt/data/media/music", "/mnt/data/qbittorrent"):
            machine.succeed(f"{ns} findmnt -rn -o VFS-OPTIONS -T {path} | grep -qw ro")
        for path in ("/srv/lidarr", "/srv/qbittorrent", f"{media}/torrent"):
            machine.succeed(f"{ns} runuser -u {name} -- test ! -x {path}")
    machine.succeed(
        f"pid=$(systemctl show -p MainPID --value jellyfin); nsenter -t $pid -m -- test /srv/jellyfin/data -ef {state}/jellyfin/data"
    )
    machine.succeed(
        f"cd {media}/music && sha256sum -c /root/checksums && test fixture.wav -ef {media}/torrent/music/fixture.wav"
    )
    machine.succeed("cd /srv && sha256sum -c /root/original-state /root/old-downloads")

with subtest(
    "Enable normal operation on the reviewed state and import within each mount namespace"
):
    machine.succeed(
        "/run/booted-system/specialisation/normal/bin/switch-to-configuration test",
        timeout=360,
    )
    wait_for_stack()
    machine.succeed("python /etc/media-api.py empty")
    machine.succeed("cd /tmp && python /etc/media-api.py download", timeout=55)
    machine.succeed("python /etc/media-api.py seed")
    machine.succeed(
        f"test $(stat -c %a:%U:%g {torrent}/music/fixture.wav) = 664:qbittorrent:987"
    )
    machine.succeed(f"test $(stat -c %a {media}/music) = 2755")
    for name in services:
        ns = f"pid=$(systemctl show -p MainPID --value {name}); nsenter -t $pid -m --"
        for path in ("/mnt/data/media/music", "/mnt/data/qbittorrent"):
            machine.succeed(f"{ns} findmnt -rn -o VFS-OPTIONS -T {path} | grep -qw ro")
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
    machine.wait_for_open_port(8888)
    machine.wait_until_succeeds("python /etc/media-api.py seed", timeout=45)
    machine.succeed(
        "tai-lung-media stop && systemctl start lidarr && ! systemctl is-active lidarr"
    )
    refusal = machine.fail("tai-lung-media prepare 2>&1")
    assert "requires the read-only review configuration" in refusal
    machine.succeed(f"cd {media}/music && sha256sum -c /root/checksums")
    machine.succeed("cd /srv && sha256sum -c /root/original-state /root/old-downloads")

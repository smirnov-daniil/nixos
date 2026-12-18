# NixOS modules

`base` is the compatibility aggregate for `preferences`; import `preferences` directly when a feature only needs shared host and user settings.

Independent feature leaves are `user-environment`, `desktop-session`, `deploy-rs-server`, `deploy-rs-initiator`, `net`, `vm`, `wsl`, `nix`, `gtk`, `pipewire`, `intel`, `zen-browser`, `browsec`, and `rex`. `user-environment`, `desktop-session`, `net`, and `wsl` import `preferences` automatically. `wsl` imports `nixos-wsl`, and `nix` imports `nix-index-database`. Set `features.vm.adminUser` when an existing account should join `incus-admin`; importing `vm` alone does not create an account or enable unrelated network policy.
`rex` re-exports the pinned upstream module and stays disabled until `services.rex.enable = true`. No host imports it. It manages a system server under a separate account, not the personal server used by `rex-tui` in Ghostty. See [Rex setup](../packages/rex/README.md); importing the module alone does not start a service or change SSH configuration.

`general` remains a compatibility aggregate for `user-environment`, `nix`, and `net`. `deploy-rs` aggregates the disabled server and initiator roles: the server role enables SSH and wheel membership for its explicit user, while the initiator role installs only the deploy-rs client. Passwordless activation is opt-in; Tai Lung uses interactive sudo and Gru is the initiator. `desktop` remains a compatibility aggregate for `desktop-session`, `gtk`, `pipewire`, and `zen-browser`, plus workstation networking, fonts, Bluetooth, and timezone policy.

Package defaults can be overridden through `user-environment.shellPackage`, `user-environment.nhPackage`, `desktop-session.terminalPackage`, `desktop-session.quickshellPackage`, `programs.zen-browser.package`, and `programs.browsec.package`. `user-environment.extraGroups` defaults to an empty list; the `general` compatibility aggregate restores the existing `wheel` and `networkmanager` memberships. The desktop session passes its Quickshell package to the Niri wrapper. `programs.browsec.users` defaults to an empty list; grant its passwordless helper access explicitly.

Deploy Tai Lung from Gru with `devenv --profile tai-lung shell flake-deploy`. First run `devenv --profile tai-lung tasks run flake:deploy-check` for a local evaluation-only preflight; it does not contact the server. The wrapper uses the flake's pinned deploy-rs client and filtered working-tree snapshot, requires a terminal, and never runs from shell entry, tests, or CI. See [the development guide](../README.md#deployment) for details.

The deployment profile connects to `ssmirnovd.online`, activates `nixosConfigurations.tai-lung` as root through the SSH user `server`, and preserves deploy-rs magic rollback and automatic rollback defaults. Tai Lung authorizes Gru's personal Ed25519 key declaratively; its matching private key must remain at `~/.ssh/personal` on Gru, and interactive activation asks for the existing `server` sudo password. The existing lower-level `deploy .#tai-lung` command is still available on Gru, but does not use the devenv wrapper's filtered snapshot or terminal/CI safeguards.

Tai Lung's ISP filters inbound TCP/22, so the host offers two inbound-port-free paths. `services.tailscale` is enabled on both hosts: run `sudo tailscale up` on Tai Lung once (it prints a login URL to open on any device), then `ssh server@tai-lung` works from the tailnet. `sanctum.nginx.sshOverTls` multiplexes SSH onto the HTTPS port: an nginx stream dispatcher peeks at the TLS SNI, terminates TLS for `remote.<domain>` and hands the session to sshd, forwards plain (non-TLS) connections to sshd as well, and proxies everything else to the HTTP server on a loopback port with PROXY protocol so client IPs survive. From Gru use `ssh homelab-tls` (SSH inside TLS, indistinguishable from HTTPS) or `ssh homelab-443` (plain `ssh -p 443`); both aliases live in `~/.ssh/config`, and `deploy` accepts `--hostname homelab-tls`.

Browser access lives in two more Sanctum leaves. `sanctum-ttyd` serves the `sanctum.terminalUser` login shell at `terminal.<domain>` behind mandatory HTTP basic auth; the login is the account name and the password is the plain-text `ttyd` SOPS secret, which the host's secrets file must contain before activation. `sanctum-cockpit` serves Cockpit at `cockpit.<domain>`: system login through PAM, then services, logs, a terminal, and reboot/shutdown (Cockpit performs its own HTTP basic login, so no nginx basic auth in front of it). nginx proxies both services via loopback. ttyd binds to `127.0.0.1`. Cockpit uses a port-only systemd socket (default `9090`), and the module does not open that port in the firewall. Both nginx endpoints are public by default; set `sanctum.services.<name>.allowedNetworks = ["100.64.0.0/10"]` to restrict the proxy to the tailnet. This does not restrict direct connections to a backend port. Tai Lung also enables Tailscale SSH (`extraSetFlags = ["--ssh"]`), reboots on kernel panic, and lets the systemd hardware watchdog reboot a hung system.

`sanctum-croc`, `sanctum-microbin`, `sanctum-ttyd`, `sanctum-vaultwarden` and `sanctum-skinem` import SOPS themselves. Hosts using only other leaves need no SOPS configuration for Sanctum. [Skinem](features/sanctum/skinem/README.md) provides independent web access with nginx TLS, optional Telegram credentials and read-only Homepage probes. The service defaults to off; its private source comes from the SSH flake input.

## Rex on Tai Lung

Tai Lung runs a [personal Rex user service](../hosts/tai-lung/_rex.nix) for `server`. Lingering starts it at boot and keeps it running after logout. The service uses the account's private Unix socket, with no new network listener. From Gru, use `rex-tui -S ssh://server@homelab-tls ls` if `ssh homelab-tls` works, or substitute another working SSH alias. See [connecting to Tai Lung](../packages/rex/README.md#connecting-to-tai-lung) for session and update instructions.

## Browsec on Gru

[Gru](../hosts/gru/configuration.nix) uses the desktop module from [Browsec Headless](https://github.com/smirnov-daniil/browsec-headless). It applies routing to the Linux account selected by `preferences.user.name`. Other accounts keep their normal routes.

Before building Gru, make sure the locked client revision is available to Nix. In a private terminal, use `sops edit hosts/gru/secrets/secrets.yaml` to set Gru's own `browsec/credentials` to a single JSON string with `email` and `password`, as in the [credential example below](#one-time-setup-on-gru). Use a Premium account. The daemon signs in automatically and stores its own session. Do not copy a session or encryption key from another machine. The configured source country `ru` describes the physical network.

After activation, start a fresh desktop session to pick up the `browsec-desktop` group and the new Quickshell wrapper. Open **Net → Routing** or run `qs ipc call controlcenter openTab browsec`. The VPN switch starts off. Check `browsec routing` for the switch and route settings. `browsec status` shows the account connection, which can be active while interception is off.

Choose **Default route** for the main exit. **Best server** compares latency across available countries. Under **Add rule**, select a domain, an installed or running application, or a running PID. Choose **Default** to follow the mode, **Direct** to bypass the VPN, or a country or **Best server** to use an independent exit. A requested country that is unavailable blocks that connection. Explicit routes override the mode.

| Panel | CLI mode | Which external TCP connections use the default exit |
|---|---|---|
| All | `all` | All |
| Only selected | `include` | Matching connections |
| Except selected | `exclude` | Unmatched connections |

For example, to route a domain and its subdomains through Germany and let Browsec choose the exit for Firefox, use these commands or the equivalent panel controls.

```sh
browsec mode include
browsec default best
browsec route add domain example.org --country de
browsec route add domain '*.example.org' --country de
browsec route add app firefox --country best
browsec enable
browsec connections
```

Rules apply to new connections immediately, including those from running programs. **Connections** shows the route, country and process when known. **Reconnect** closes all intercepted TCP connections, including direct ones. Applications decide whether to reconnect. Use `browsec disable` to restore ordinary networking before removing the module. The switch survives a reboot. `browsec disconnect` leaves interception in place.

The CLI and panel share `~/.config/browsec/routing.toml`. No rebuild is needed. This file gives the same routes as the CLI example.

```toml
mode = "include"
default = "best"

[[rules]]
domains = ["example.org", "*.example.org"]
route = "de"

[[rules]]
applications = ["firefox"]
route = "best"
```

Replace the file atomically and keep it writable only by its owner. Invalid TOML blocks new intercepted connections. CLI edits rewrite the file and discard comments. PID rules exist only in memory. They match one process instance, exclude its children and expire when it exits or `browsec-policy` restarts.

PID rules take precedence over domains, then applications. The first match within each group wins. Check `browsec processes` for the executable that owns the socket. A browser may use a separate network process. Domain rules use the visible HTTP Host or TLS server name (SNI). With ECH only the outer name is visible. Without a name, application rules and the mode still apply. A wildcard `*` can span dots, so `*.example.org` matches nested subdomains but excludes `example.org` itself.

While enabled, DNS on port 53 uses HTTPS through the main exit, even for direct rules. Other external UDP, including QUIC, is blocked. Loopback, private and link-local networks, multicast, `tailscale0` and TCP port 22 bypass interception except for DNS. If the switch and connectivity disagree, check `systemctl status browsec-desktop-guard browsec-policy browsec-dns browsec-headless`.

## Browsec on Tai Lung

[The host policy](../hosts/tai-lung/_browsec.nix) uses the private [Browsec Headless](https://github.com/smirnov-daniil/browsec-headless) TUN module. It selects Radarr, Sonarr, Lidarr, Prowlarr, Bazarr and Seerr by service UID. This covers all their external TCP connections, including provider and metadata requests. DNS uses HTTPS through the tunnel. Other external UDP is blocked. Loopback connections between services stay local. In split mode sing-box sends TCP to RFC 1918 and IPv6 unique-local addresses directly. qBittorrent, Jellyfin, SSH and Rex are outside the policy. There is no new inbound firewall port. Any local process can use the unauthenticated SOCKS5 listener at `127.0.0.1:14080` while connected.

The six services lose public internet access **as soon as this configuration is activated**, until the first Premium login succeeds. The same restriction applies when Browsec disconnects. The packet filter starts before the six services. If the filter fails, they cannot start, but the host does not enter emergency mode for that failure. Leave in-app proxy settings off, including old HTTP proxies at `localhost:1080`. The standalone Xray service is retired. Browsec runs its own Xray process. No application databases are edited.

### One-time setup on Gru

The pinned client fetches the official [Desktop 1.5.3 package](https://github.com/brwinfo/desktop-release/releases/tag/v1.5.3) and checks the SHA-256 of both the download and `app.asar`. The system closure includes the public profile without installing Electron. Do not copy a Desktop session, account or key to the server.

Check SSH read access to the pinned revisions of both private inputs. From the repository root on Gru, run `sops edit hosts/tai-lung/secrets/secrets.yaml` in a private terminal. Remove the obsolete top-level `xray` entry if present. Add the Premium credentials as **one JSON string** under `browsec/credentials`, not two separate YAML fields:

```yaml
browsec:
  credentials: |-
    {"email":"…","password":"…"}
```

Enter the real values only inside the SOPS editor. Use JSON escapes for quotes and backslashes. Save and commit only the encrypted file. The host build checks that the key exists. `auth.sourceCountry = "ru"` describes Tai Lung's physical network, independent of the exit policy `best:nl,de`.

Follow the [normal preflight and deployment](#tai-lung-normal-operation) from Gru. Do not rerun the media migration. Systemd loads the root-only secret with `LoadCredential`. Browsec signs in automatically on first startup, reuses its saved session on restart and can sign in once more when the account API rejects an expired session. Changing the SOPS value restarts the daemon but does not replace a valid session.

### Check the connection on Tai Lung

Reconnect as `server` in a fresh SSH login for membership in `browsec-operators`. Existing Rex shells may still have the old groups. Wait for `connected` and `ready`, then check the catalog **as Radarr** with no explicit proxy and try `tmdb:273248` in Add New. A request as `server` follows the direct route and is not a test of this policy.

```sh
browsec status
browsec tun status
sudo -u radarr -- curl -q --noproxy '*' -sS --max-time 20 -o /dev/null \
  -w 'HTTP %{http_code} %{content_type}\n' https://api.radarr.video/v1/movie/273248
```

Expect `200 application/json`. `ready` alone does not establish that Cloudflare accepts the exit. Use `browsec countries` and `browsec connect de` to try another exit. `browsec connect` returns to `best:nl,de`. These operations affect all six services. `browsec disconnect` persists across restarts and keeps the filter in place.

An explicit `logout` or a rejected sign-in can block automatic login across restarts. If the daemon remains `logged-out` after correcting the secret and deploying, retry once as the service owner: `sudo -u browsec-headless -- /run/current-system/sw/bin/browsec --runtime /run/browsec-headless login --configured`. This uses the loaded credential without prompting for the account password.

If lookups fail, check `systemctl is-active browsec-guard browsec-tun browsec-headless` and `grep '^nameserver' /etc/resolv.conf`. The six services need a non-loopback DNS destination routed to the TUN. The module disables host lookups in nsncd system-wide so DNS queries originate from the application's UID. Other users, including the Browsec daemon itself, still need working system DNS.

Before intentionally removing the TUN module or rolling back to a generation without it, run `sudo browsec tun off` on Tai Lung. This explicitly restores direct access for the six users and removes the module's independent nftables table. Stopping sing-box alone does neither. If retaining this generation, `sudo browsec tun split` restores protection. Only administrators can change TUN mode.

## Optional Nixflix stack

Tai Lung imports [sanctum-media](features/sanctum/media/default.nix) with a [guarded cutover](#tai-lung-media-cutover). On other hosts, import `self.nixosModules.sanctum-media` separately and set `sanctum.media.enable = true` to switch the eight media entries together. The module keeps the Sanctum registry, Homepage names and proxy ports. It runs the four Arr services, Jellyfin, Seerr and qBittorrent through Nixflix and uses the native Bazarr module. Do not separately enable their native daemons. This does not migrate files, provision indexer accounts or change a host's mount table.

Set `mode`, `jellyfinAdmin` and `resumeStorage` (`Legacy` or `SQLite`) explicitly. Verify `uids` and `gids` against the host before importing existing state. For API provisioning, configure SOPS with `media/{sonarr,radarr,lidarr,prowlarr}/{api,username,password}`, `media/qbittorrent/{username,password,pbkdf2}`, `media/jellyfin/{api,password}` and `media/seerr/api`. The qBittorrent WebUI needs the serialized `@ByteArray(...)` hash for the same password used by API clients. Never put credentials in the Nix config. The [fixture](../checks/_media-fixture.nix) is for isolated tests only.

Mount the Btrfs subvolume `/media` at `mediaDir` (default `/srv/media`). Keep `music`, `movies`, `tv` and `downloads/torrent/{music,movies,tv,prowlarr,default,temp}` in that subvolume, without nested mounts. Separate mounts or subvolumes prevent hardlinks. Put private application directories under `stateDir` (default `/var/lib/sanctum-media`). For restored data, prepare the shared directories and verify group write access first. The module does not recursively change existing files.

The operator supplies root-owned `0600` approval files in `stateDir` while services are stopped. On Tai Lung use `tai-lung-media start` instead of creating them manually. These files gate startup; they do not prove a backup is restorable. For independent recovery, back up the databases, the client profile, the music library and both old music download trees.

- `fresh`: `.fresh-approved` only. Initialize empty state and configure applications via their APIs. Repeating startup can remove undeclared clients and roots. Never use this mode to reset just one application.
- `adopt`: `.restore-verified` instead of `.fresh-approved`. Require the restored qBittorrent profile and old `/srv/qbittorrent` mount (subvolume `/qbittorrent`). Keep client settings, skip Jellyfin XML installation and disable API configuration services. The applications themselves can still migrate their databases.
- `managed`: require `.restore-verified` and `.download-policy-verified`. Install the qBittorrent INI and four category paths with inherited limits, and set Bazarr connections even if `approved = []` unless `restoredCredentials` is enabled. Review global settings and Automatic torrents before this step: changed paths can move data. To start with no torrents, leave the cold client profile outside the new state tree and keep old downloads intact. Set `legacyDownloads = false` only when the old mount is no longer needed. List reviewed Arr service names without `.service` in `approved`, including their prerequisites. Leave indexer reconciliation off until the complete list is known.

`devenv shell flake-test sanctum-media-invariants` checks the registry, settings and startup guards. `devenv shell flake-test sanctum-media-vm` runs a Linux VM with synthetic accounts, a separate Btrfs disk and only loopback networking. The VM requires KVM: software emulation can exceed application startup deadlines. If only the local user has KVM access, build and run the same test driver from a devenv shell without changing device permissions or disabling the Nix sandbox:

```bash
src=$(nix eval --impure --raw --expr '(import ./tools/_sources.nix).snapshot (toString ./.)')
system=$(nix eval --impure --raw --expr builtins.currentSystem)
work=$(mktemp -d)
nix build --no-write-lock-file "path:$src#checks.$system.sanctum-media-vm.driver" --out-link "$work/driver"
(cd "$work" && ./driver/bin/nixos-test-driver --no-interactive)
```

The VM checks actual client settings and a private loopback download. After switching from review to normal operation it calls `ln` as the application users inside their service mount namespaces, restarts qBittorrent and verifies the completed torrent. It does not exercise matching external releases, tagging tracks or importing them through an indexer. Neither check activates a host.

### Tai Lung media cutover

[The host](../hosts/tai-lung/_media.nix) selects `managed`, `approved = []` and `restoredCredentials = true`. This last setting is restricted to that combination. It preserves the credentials and connections in the restored databases and configuration files, including Bazarr. No media SOPS entries or API configurators are used. The four Arr services read API keys from their own `config.xml` and report readiness through `/ping`. Nixflix requires form login here; confirm the existing accounts work before switching. Jellyfin keeps its users. A systemd credential supplies just the previous WebUI login and PBKDF2 hash to a clean qBittorrent profile. Peer settings, queue preferences, torrents and resume files are not imported.

For an already migrated host, skip to [normal operation](#tai-lung-normal-operation). The following one-time procedure requires the **review configuration** (`review = true` in [configuration.nix](../hosts/tai-lung/configuration.nix)), not the current normal configuration. `prepare` refuses to run outside review. Check recovery access and record the current system generation. Build the new host on the deployment machine before scheduling downtime. Keep the original application directories mounted. The working copies below are not an independent backup; losing the media disk would still lose the music.

1. On the deployment machine run `devenv --profile tai-lung tasks run flake:deploy-check`, `devenv --profile tai-lung tasks run flake:host` and `devenv shell flake-check` before stopping services. Use the same source for deployment. Deploy-rs runs `nix flake check` with builds, so the Nix builder must be able to run the KVM test. A manual driver run does not satisfy this check. If any command fails, leave the original services running.
2. On Tai Lung record `readlink /nix/var/nix/profiles/system` and `readlink -f /run/current-system`. Keep that generation available for recovery. Stop incoming requests, imports and scans. Run `sudo systemctl stop seerr bazarr prowlarr sonarr radarr lidarr jellyfin qbittorrent` and confirm all eight show `inactive` with `systemctl is-active` before continuing. If a stop failed or timed out, do not deploy.
3. On the deployment machine run `devenv --profile tai-lung shell flake-deploy`. On the first deployment, the missing `.enabled` marker keeps the new services stopped. Check all eight units again. If deploy-rs rolls back, check the active generation and do not run the migration commands.
4. On Tai Lung run `sudo /run/current-system/sw/bin/tai-lung-media prepare` once. The [command](../hosts/tai-lung/media-cutover.sh) checks mounts, copies seven application trees to private SSD staging, remaps DynamicUser ownership on the copies, compares checksums and checks SQLite integrity. It leaves the old profile and both old download trees in place. It refuses to overwrite an existing destination. Investigate any failure before proceeding; never delete existing data to force a retry.
5. After reviewing the staged state and download policy, run `sudo /run/current-system/sw/bin/tai-lung-media start`. Verify the original logins, media, history and requests, and an empty torrent list. In review mode the services have read-only access to the media tree and network access only via loopback. Existing nginx routes are unchanged. Do not start downloads or imports yet.
6. A successful `start` keeps automatic startup enabled across reboots. If the session is interrupted, check the services and the `.enabled` marker before retrying. For rollback, first run `sudo /run/current-system/sw/bin/tai-lung-media stop` and verify all eight stopped. Restore the recorded system generation using the recovery console and verify the original services use the original state. Never point older applications at migrated databases. Deploy-rs rollback does not cover these manual steps.

### Tai Lung normal operation

The host selects `review = false`. Before switching, verify that the review generation is healthy, all eight services are active, `/var/lib/sanctum-media/.enabled` exists and the restored accounts, connections, library roots and pending jobs are correct. Verify the four category paths under `/srv/media/downloads/torrent` and check `sudo -u lidarr test -w /srv/media/music` on Tai Lung. If it fails, new artist directories need separate permission approval. Check existing artist directories individually. The switch does not change library ownership or modes.

Run the three preflight commands in step 1 on the deployment machine, then `devenv --profile tai-lung shell flake-deploy`. Do not repeat `prepare`, clear the client profile or recreate the approval markers. Startup reuses the working databases and the current qBittorrent queue. It reapplies the managed INI and category settings, so do not rely on UI-only changes to these settings surviving a restart.

Scheduled imports can resume immediately. External search needs a [connected Browsec session](#browsec-on-tai-lung). No new management port is opened. qBittorrent can write downloads, Bazarr can write subtitles under TV and movies, and Jellyfin keeps read-only library access. Each importer needs downloads and its own library on one writable mount for hardlinks; the other two libraries stay read-only. Original application directories and the two old download paths remain hidden. A library file may still share an inode with an old download: editing its tags in place changes both names. Reverting to the review generation restricts further writes but does not undo changes or replace a backup.

Check the queue and import one new download. `stat -c '%d:%i %h %n' -- "$download" "$imported"` should show the same device and inode for both files and a link count of at least two.

### FLAC albums on Tai Lung

For a single-file release, keep `Album.flac` and `Album.cue` together in the qBittorrent `music` category or under `/srv/media/music`. TrackFS also accepts `Album.flac.cue`, embedded CUE text and native FLAC cue sheets. A native index without titles produces numbered tracks. TrackFS can also read 16-bit and 24-bit APE and WavPack images with matching external CUE files. For separate tracks, keep using Lidarr. On startup the Lidarr preferences move enabled FLAC and FLAC 24bit entries to the preferred end of the `Any` and `Lossless` profiles. Other profiles and cutoff IDs stay unchanged.

Jellyfin sees a read-only view at its existing music path. The virtual `CUE Albums` directory includes images from `/srv/media/downloads/torrent/music`. Keep those downloads while they are part of the library, even when Lidarr reports a failed import. Run a music library scan after adding an album or wait for the scheduled scan. Changes behind FUSE can go unnoticed by the real-time monitor.

Check `systemctl status trackfs jellyfin` and `journalctl -u trackfs` if the library is unavailable. Jellyfin depends on the mount to avoid indexing an empty view. TrackFS reads the source files and temporarily encodes individual tracks under `/var/cache/trackfs`. The first scan computes exact sizes for seeking. It can take longer than subsequent scans. qBittorrent sees the original filesystem. Lidarr uses that same filesystem outside the album mounts.

For a verified single-image album already split into individual FLAC files, `trackfs-catalog LIBRARY DOWNLOADS ARTIST/ALBUM RELEASE/IMAGE OUTPUT.json` compares the stream properties and PCM digests and saves the names, tags and artwork. Quote paths containing spaces. Independently compare decoded samples and check the new view before removing any originals. Keep the release and its CUE file available. Store reviewed catalogs under `/var/lib/sanctum-media/trackfs` with read access for TrackFS. The generated view keeps the existing artist and album paths. A catalog applies to the specific image and track order it verified.

For releases whose manually split tracks must be kept, put a JSON object in `manual.json` in the same catalog directory. Each entry maps one download folder name to its artist and album path relative to the library. TrackFS omits the corresponding virtual tracks while the library album contains FLAC files.

Add only verified relative album paths to `mappedAlbums` in [the host module](../hosts/tai-lung/_trackfs.nix). Lidarr then sees those albums through read-only bind mounts. Keep the artist root writable for ordinary imports and disable automatic retagging or upgrades for virtual albums. Rescan the artist and check the track associations before removing any files.

## Add a Sanctum service

A typical service needs two changes: define a leaf and register its name. For example, to add Prometheus, create `nixos/features/sanctum/prometheus/default.nix`:

```nix
import ../_service.nix "prometheus" ({
  cfg,
  lib,
  ...
}: {
  options.port = lib.mkOption {
    type = lib.types.port;
    default = 9095;
  };

  registry = {
    inherit (cfg) port;
    allowedNetworks = lib.mkDefault ["100.64.0.0/10"];
    homepage = {
      enable = true;
      category = "Monitoring";
      name = "Prometheus";
    };
  };

  config.services.prometheus = {
    enable = true;
    listenAddress = "127.0.0.1";
    inherit (cfg) port;
  };
})
```

Add `"prometheus"` to `serviceNames` in [default.nix](features/sanctum/default.nix). This imports `sanctum-prometheus` into the `sanctum` aggregate and generates standalone and enabled checks. An unlisted export fails `nixos-inventory`. Only add an entry to `sanctumFixtures` in [checks/nixos-modules.nix](../checks/nixos-modules.nix) if the enabled check needs extra setup, such as a user or an encrypted SOPS file.

```sh
devenv shell flake-test nixos-inventory
devenv shell flake-test nixos-module-sanctum-prometheus
devenv shell flake-test nixos-enabled-sanctum-prometheus
devenv shell flake-test nixos-aggregate-sanctum
devenv shell flake-test sanctum-invariants
```

Registration leaves the service off. On a host that imports `sanctum`, set `sanctum.prometheus.enable = true;` to run it. A host can also import `sanctum-prometheus` alone. Enable `sanctum.nginx` and `sanctum.homepage` separately for the proxy and dashboard, importing those leaves too if the host does not use the aggregate. The example uses port 9095 to avoid Cockpit's 9090 and restricts nginx access to the tailnet range.

### Service interface

[`_service.nix`](features/sanctum/_service.nix) exports `nixosModules.sanctum-<name>`, imports `sanctum-core` and adds `sanctum.<name>.enable`. The callback receives `cfg` (the service's options), `sanctum` (all Sanctum settings), the NixOS `config`, `lib`, `pkgs`, `name`, `inputs` and `self`. Use `imports` for prerequisites, `options` for service settings and `description` for the enable option. The helper applies `config` and `registry` only when enabled. Keep package overrides, credentials and upstream NixOS settings in the leaf.

- For HTTP, `registry` creates an enabled [`sanctum.services.<name>`](features/sanctum/_core-options.nix) entry with domain `<name>.<sanctum.domain>`. [nginx](features/sanctum/nginx/default.nix) proxies to the loopback address on `registry.port`, which must be nonzero. Empty `allowedNetworks` means public access. [Homepage](features/sanctum/homepage/default.nix) lists entries with `homepage.enable = true` and monitors the HTTPS link unless `siteMonitor` overrides it. See [Sonarr](features/sanctum/arr/sonarr.nix) for a fixed-port example.
- For a custom virtual host, set `registry.reverseProxy = false` and define the routes in the leaf. Skinem imports and enables nginx, uses [its own routes](features/sanctum/skinem/_virtual-host.nix) and registers a separate health URL and widget. All enabled entries need distinct domains. nginx also reserves the base domain and the SSH-over-TLS name when configured.
- For raw TCP or infrastructure, omit `registry`. [Croc](features/sanctum/croc/default.nix) configures its own ports and firewall. Like [ttyd](features/sanctum/ttyd/default.nix), it imports SOPS itself and passes secrets through systemd credentials. Never put secret values in the registry.

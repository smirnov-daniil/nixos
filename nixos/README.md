# NixOS modules

[Host and task guide](../docs/README.md) · [Exported modules and services](../docs/catalog.md) · [Deployment](../hosts/tai-lung/README.md) · [Add a Sanctum service](#add-a-sanctum-service)

The host directory supplies `networking.hostName`. Import `modules.nixos.user-account` for the primary account name without enabling account creation.

The catalog separates [automatically imported features](../docs/catalog.md#modulesnixos) from [explicit imports and hosts](../docs/catalog.md#nixosmodules). `wsl` imports `nixos-wsl`, and `nix` imports `nix-index-database`. Set `features.vm.adminUser` when an existing account should join `incus-admin`; importing `vm` alone does not create an account or enable unrelated network policy.
`rex` re-exports the pinned upstream module and stays disabled until `services.rex.enable = true`. No host imports it. It manages a system server under a separate account, not the personal server used by `rex-tui` in Ghostty. See [Rex setup](../packages/rex/README.md); importing the module alone does not start a service or change SSH configuration.

[user-account](features/user-account.nix) creates the account when `features.user-account.enable = true`. The account is named by `features.user-account.name`. This does not select a shell or grant administrative groups. [access.wheel](features/access.nix) grants that account `wheel`, plus `networkmanager` only when NetworkManager is enabled. Set additional groups directly in `users.users.<name>.extraGroups`. Importing `user-account` or `environment` alone leaves existing group assignments untouched.

Import `modules.nixos.nix`, `modules.nixos.net` or `modules.nixos.nh-clean` individually outside the host loader. Enable Nix tooling with `features.nix.enable` and network defaults with `features.net.enable`.

[nh-clean](features/nh-clean.nix) selects the wrapped package when `programs.nh.enable` is set. `programs.nh.clean.enable` separately enables cleanup with `--keep 5 --keep-since 7d`. Override the package with `programs.nh.package`. When nh is enabled, the login bundle uses that same package. A standalone bundle carries its own nh. Both the bundle and the system use [one Nix tool list](../packages/_nix-tools.nix), so other accounts retain the system tools. The wrapper takes precedence over the nixpkgs default but not over a caller's `mkDefault`.

`deploy-rs` aggregates the disabled server and initiator roles: the server role enables SSH and wheel membership for its explicit user, while the initiator role installs only the deploy-rs client. `features.deploy-rs.server.passwordlessSudo` grants unrestricted passwordless sudo. It defaults to false. Tai Lung keeps this option off and defines narrower rules in its host module. Gru and Aku install the initiator client. Installing the client grants no server access. The server role enables OpenSSH by default and rejects an explicit `services.openssh.enable = false`.

### Host profiles

All four NixOS hosts use [profiles.system](../modules/system.nix) for Nix tooling, networking and the default time zone (`Europe/Moscow`). Set `time.timeZone` on a host to choose another zone or `null` to leave `/etc/localtime` unmanaged by this option.

[Aku](../hosts/aku/default.nix) and [Lich](../hosts/lich/default.nix) enable [profiles.personal](../modules/personal.nix) for the account, shell, nh and state version. Set NixOS options directly in `default.nix`. Host settings override profile defaults. Neither profile grants the account administrative groups.

On WSL, set `access.wheel = true` explicitly. The upstream module already grants the default user wheel membership and defaults to passwordless sudo. Omitting that choice or setting it to false is an error, not a way to revoke access. The default user comes from `features.user-account.name`. `access.incusAdmin = true` grants this account access to Incus and requires `virtualisation.incus.enable = true`. Omitting it leaves the Incus service available without that grant.

[Lich](../hosts/lich/default.nix) enables `features.wsl-no-wifi.enable`. Its [wsl-no-wifi](features/wsl-no-wifi.nix) module keeps Wi-Fi unmanaged in NetworkManager and forces both wireless and iwd off. This is not a WSL default: Aku keeps iwd. Lich has no Incus administrator or deploy client. Its [hardware module](../hosts/lich/hardware.nix) mounts `/mnt/z` before binding `/mnt/z/workspace` at `/workspace`.

[Gru](../hosts/gru/default.nix) enables the same system and personal profiles as Aku and Lich. With `desktop.enable`, the shared modules configure [fonts and Bluetooth](features/desktop-components.nix), [GTK and the portal](features/gtk.nix) and [PipeWire](features/pipewire.nix). Override `hardware.bluetooth.enable` or `services.pipewire.enable` directly. The [local module](../hosts/gru/configuration.nix) keeps the GPU render path, mirror policy, routing restriction and credential bindings. Gru and Tai Lung enable the [Intel graphics drivers](features/intel.nix) with `custom-hardware.intelgpu.enable`. Gru sets `security.polkit.enablePkexecWrapper = true` explicitly. Without this setting the setuid wrapper stays off, while polkit and its authentication agent remain available.

The font set in `modules.nixos.desktop-components` includes `corefonts`. Gru permits unfree packages through [its Nix policy](features/nix.nix). For standalone use with `desktop.enable`, allow `corefonts` in the host’s licensing policy. To allow just this package, set `nixpkgs.config.allowUnfreePredicate = p: lib.getName p == "corefonts";` in the local module.

The [Gru adapter](../hosts/gru/configuration.nix) derives the render device from the same [PCI address](../hosts/gru/intel.nix) as PRIME and defaults to mirroring support only when Niri is installed. `features.wireguard.interfaces` is independent of `services.tailscale.enable`. Disabling Tailscale leaves `wg0` intact. The [Solaar rule](features/_solaar-switch.nix) uses `features.solaar.switch` when `programs.solaar.enable` is set and sends the mouse to the opposite slot when the keyboard leaves slot `from` (0 or 1). It assumes exactly two paired machines. [Hardware](../hosts/gru/hardware.nix) owns PRIME and boot settings; the loader also imports Disko. Run `devenv shell flake-test gru-host-data` for alternative sessions and roles and `devenv shell flake-test gru-disko` for hardware.

### Login shell

Import `modules.nixos.environment` outside this flake. Set `features.environment.enable = true` to create the account named by `features.user-account.name` with the same wrapped Zsh as `packages.<system>.environment`. This module does not grant wheel membership or enable nh cleanup. Set `environment.bundleShell = pkgs.bashInteractive;` to wrap Bash with the same tools instead. Set `environment.editorPackage` to change `EDITOR` in the bundle. To supply an already configured login shell, set `environment.shellPackage`. This replaces the whole package, so the module does not install a second copy of the tools.

Package values belong in the host's local NixOS module, not its literal `default.nix`. On [Gru](../hosts/gru/configuration.nix), add `pkgs` to the inner module arguments and set `environment.bundleShell = pkgs.bashInteractive;`. To choose the wrapped Helix independently, set `environment.editorPackage = self.packages.x86_64-linux.helix;`. For a different platform use its package set. These are login defaults, not changes to the standalone [environment package](../packages/environment.nix).

The bundle passes `environment.vcsAuthor` to Git and jj as a default for `user.name`. It does not set an email or export author variables. A standalone shell supplied through `environment.shellPackage` owns its own tools and settings. See [Git and jj defaults](../docs/README.md#git-и-jj).

### Desktop programs

Outside this flake, import `modules.nixos.niri` or `modules.nixos.umbriel` alongside a terminal and a panel. For example, import `modules.nixos.foot` and `modules.nixos.quickshell`, then set `desktop.enable = true; desktop.foot.primary = true; desktop.panel.quickshell.enable = true;` and enable the compositor. Other choices are `modules.nixos.ghostty`, `modules.nixos.zen` and `modules.nixos.chromium`. Hosts in this flake import these program modules automatically. See [Gru](../hosts/gru/default.nix) for selection. Use each program's `package` option in a NixOS module to substitute a package.

For another terminal, follow [Foot](features/foot.nix). Its module supplies `desktop.terminal` with a package and an argument list. A browser supplies `desktop.browser` with a package. A program can be installed without claiming either role. A primary program with explicit `enable = false` stays in the closure for direct invocation but is not added to the system profile.


See [Deploying Tai Lung from Gru](../hosts/tai-lung/README.md) for deployment commands and [the development guide](../README.md#deployment) for preflight, build limits and rollback.

### Desktop session startup

Set `desktop.enable = true` to manage the desktop. Enable sessions with `programs.niri.enable` and `programs.umbriel.enable`. The [desktop-session module](features/desktop-session.nix) selects a single enabled session automatically. With both, set `services.displayManager.defaultSession` explicitly to `"niri"` or `"umbriel"`. The upstream Niri default does not count as an explicit choice. The [greeter](../README.md#desktop-sessions) can start either installed session. Only the running compositor starts its panel, clipboard watcher and idle timer.

Add commands or packages to `desktop-session.autostart` for both sessions. Use `desktop-session.niri.autostart` and `desktop-session.niri.binds` for Niri only. [Display mirroring](features/display-mirror.nix) uses these for kanshi and the monitor shortcut. Set `desktop-session.niri.renderDrmDevice` to select the Niri render device. With managed sessions, `programs.niri.package` selects the underlying Niri executable. The module wraps it with the session configuration and uses it for monitor control.

On Gru, `desktop.panel.quickshell.enable = true;` selects the panel for both sessions. Set `desktop.panel.quickshell.install = false;` to keep it out of the system profile without changing the selection. Setting `desktop.panel.quickshell.install = true;` without enabling the panel installs the wrapper without a notification server and does not start it. Change its base executable with `desktop.panel.quickshell.package`. To replace it, disable Quickshell and provide [desktop.panel.provider](../packages/_panel.nix) in another module. Supply a package and a lock command that waits for the compositor to confirm the lock. The menu falls back to which-key. Actions missing from the panel have no default shortcuts.

With the default Gru bindings, `Mod+S` searches installed applications. Start with `@` for open windows, `>` for panel actions or `#` for tray items. Tab and Shift+Tab select rows in the application and window lists. The bar shows the first three tray icons. Expand the rest with the chevron or search all of them with `#`.

All three search panels (`Mod+S`, `Mod+Tab`, `Mod+V`) accept text immediately. Use Ctrl+J/K while typing or press Escape for normal mode. There, `j/k` selects a row, `h/l` moves the cursor, `i` or `/` resumes typing and Escape closes the panel. Enter activates the selection.

Gru uses pixel icons for system controls and prefers native application logos from hicolor. Hover over a workspace for its layout or the clock for the date. `Mod+Tab` shows the selected window’s workspace. The diagram fits Niri tiles into the preview, including tiles outside the viewport. If any tile lacks coordinates, the diagram uses equal columns. It never captures window contents. Use Niri’s `Mod+O` for the live overview. In the calendar, `h/l` changes the month. `j/k` scrolls notification history. In the session menu `h/j/k/l` selects an action, Enter confirms it and Escape cancels. The direct keys for Lock and Hibernate are `a` and `b`. In `Mod+V`, Tab expands the selected cliphist preview without decoding the original clipboard item.

Control Center keeps the same 380 × 520 frame across tabs, capped to the screen height. Use `1–4` for Network, Bluetooth, Audio and System, or `j/k` and Tab/Shift+Tab to move between controls. The underline marks the active tab or power profile. Moving focus to another profile does not apply it until you press Enter. `h/l` switches tabs, adjusts a slider or moves within a group of options. Enter selects the focused option. On a device, `l` shows details and `h` hides them. Enter connects or disconnects. On Bluetooth, Delete asks to forget a paired device. Confirm with Enter or cancel with Escape. On Network, `r` scans for Wi-Fi. On Bluetooth, `r` starts or stops discovery. Password fields accept text directly. Escape cancels the prompt. Under Routing rules, Escape returns one level.

Use `>Audio` or `>звук` to open the mixer. Enter selects a device and Space toggles mute on an application stream. Volume and brightness share one on-screen indicator. It shows the last change for one second. Muting empties the bar without changing the saved volume. The bar stops at 100% even when PipeWire allows amplification. For per-application routing use the desktop menu’s Audio action (pavucontrol by default). The bar reports active PipeWire audio and video input links, not hardware access outside PipeWire. Video can include a screen share. `>Keep awake` requests idle inhibition for 30 minutes. Use the cup icon or `>Resume` to end it early. The System tab’s manual toggle has no timeout.

The wrapped Quickshell executable exposes these calls directly. Use its full path if `qs` is not on PATH. The following examples read state, open the mixer and change shell settings:

```sh
qs ipc call controlcenter status
qs ipc call controlcenter openTab audio
qs ipc call controlcenter close
qs ipc call controlcenter setAwake true 30
qs ipc call controlcenter setAwake false 0
qs ipc call controlcenter setNightTemperature 4000
qs ipc call controlcenter setNightLight true
qs ipc call controlcenter setDnd true
qs ipc call controlcenter setScheduledDnd false
```

`status` returns JSON. `tab` is `network`, `bluetooth`, `audio`, `system`, `browsec` or null when closed. `awakeUntil` is the timer deadline in Unix milliseconds or null. Use `true 0` for no deadline, or 1 to 1440 minutes for a timer. Night temperature accepts 2500 to 6500 K. The night light fields describe the requested settings, not measured display output. `effectiveDnd` includes the schedule. When shell notifications are disabled, the three DND fields are null and their setters return false. For device automation use `nmcli`, `bluetoothctl`, `wpctl`, `brightnessctl` or `powerprofilesctl`.

Exactly one notification server must run. A panel that handles notifications sets `notifications = true` only when `desktop.notifications.external` is null. A panel without a server needs an external one, for example `desktop.notifications.mako.enable = true;`.

With [mako selected](../README.md#desktop-sessions), the compositor starts one mako process alongside the panel. Do not start a second notification server in `autostart`. Quickshell still provides the lock screen and sends battery alerts through D-Bus.

On Gru the [idle timer](../packages/_desktop-idle.nix) requests the [Quickshell lock](../packages/_quickshell-lock.nix) after `desktop-session.idle.lockAfter` seconds (default 300). The lock command waits for confirmation from the compositor. The timer blanks the outputs after `blankAfter` seconds (default 600). Both intervals must be positive and blanking must come after locking.

## Tai Lung server integrations

Tai Lung uses Bash without the personal CLI bundle. `environment.editorPackage` selects both the system editor and the `EDITOR` command. The default is unwrapped Kakoune.

Tai Lung enables [profiles.alwaysOn](../modules/always-on.nix). Its overridable defaults disable sleep, ignore lid and power events, reboot ten seconds after a panic and set the runtime and reboot watchdogs to 30 seconds and five minutes. [OpenVPN](../hosts/tai-lung/openvpn-manual.nix) stays manual. The LAN interface uses DHCP and supplies Homepage’s network metric. [Homepage](../hosts/tai-lung/homepage.nix) binds its dashboard and Glances to loopback. Widget credentials require both the media services and the corresponding widgets. [Minecraft](../hosts/tai-lung/minecraft.nix) selects the configured version from the upstream overlay and registers only enabled servers’ ports in Sanctum.

## Mesh connectivity

[The mesh module](features/mesh.nix) leaves `features.mesh.link` at `null` without a provider. One provider supplies the interface, the node name or an IPv4 address in its network (`endpoint`) and two private prefixes (IPv4, including shared address space, then IPv6 ULA). An optional `directIPv4Probe` names the route probe (`tailscale-ping` or `null`). The [deploy adapter](../hosts/tai-lung/node.nix) uses the endpoint. The [route checker](../tools/deploy_route.py) verifies the detected or supplied address against the local interfaces and routes. Only `features.mesh.trustInterface` grants firewall trust. The [NetworkManager WireGuard profiles](features/wireguard.nix) never select a mesh or grant that trust.

[The Tailscale adapter](features/mesh-tailscale.nix) supplies the default link when `services.tailscale.enable` is true. An explicit `features.mesh.link` replaces it, even if Tailscale stays running. It uses the final interface name, host name and [tailnet prefixes](../profiles/tailscale.nix). Disabling the service removes that default and its firewall trust. Gru uses client routing without trusting the tunnel. Tai Lung trusts the interface, opens the Tailscale UDP port separately and does not route traffic for other nodes. The [Tai Lung adapter](../hosts/tai-lung/tailscale.nix) requires Tailscale SSH to stay off. Git uses the selected mesh prefixes. Pecunia uses the selected adapter’s `privateHttps` function. Setting a link describes an existing tunnel; it does not install a VPN. Without a private HTTPS adapter, set `sanctum.pecunia.api.tailnetPort = null;` to keep the API on loopback. Otherwise evaluation rejects the requested publication.

## Tai Lung deployment access

[Tai Lung](../hosts/tai-lung/default.nix) selects `access.deployFrom = ["lan" "mesh"]`. The [SSH policy](../hosts/tai-lung/ssh.nix) restricts deploy and operator logins to the selected sources: the [home LAN](../profiles/home-lan.nix) and the active mesh prefixes. With no usable source, both logins are denied. These prefixes are separate from the private ranges used to check a direct LAN route.

[Private web access](../hosts/tai-lung/private.nix) uses the LAN and active mesh regardless of `access.deployFrom`. With neither network, the generated ACL stays loopback-only and NixOS rejects the configuration if Homepage, ttyd or Updaterr is enabled. An empty ACL would make the service public.

Tai Lung uses ordinary OpenSSH on the LAN and over Tailscale. The host sets `--ssh=false` to stop Tailscale SSH intercepting port 22. This also removes the Tailscale browser console. Before activation verify that Gru can use the `server` key via port 443. After switching, verify the OpenSSH host key independently: a previous Tailscale SSH host key is not the OpenSSH host key.

[Tai Lung's account settings](../hosts/tai-lung/default.nix) select public keys by name under `access.sshKeys`. To add a key, put one Ed25519 public key in a `.pub` file beside the others in `hosts/tai-lung/keys/`, register the file under its role in [the key map](../hosts/tai-lung/ssh-keys.nix), then add its name to that role's list. Never reuse a key across roles, even with a different comment. Keep a working administrator key in `access.sshKeys.admin` for recovery. Run `devenv shell flake-test tai-lung-settings` after changing the selection.

Use one dedicated key per initiator in `access.sshKeys.deploy`. The [account module](../hosts/tai-lung/accounts.nix) passes these to `features.deploy-rs.server.authorizedKeys`. Keep the corresponding private key at `~/.ssh/tai-lung-deploy` on each initiator. The [LAN adapter](../hosts/tai-lung/lan.nix) sets `features.deploy-rs.server.lanNetworks` to the verified private IPv4 LAN prefix. An empty LAN list leaves only the mesh if selected and active. With `features.deploy-rs.server.enable = false`, or without a key or permitted network, the host omits the deploy account and denies that login. The deployment profile then uses `server` with interactive sudo. It never retries `server` after a failed deploy login. For the deploy account the wrapper checks `access.deployFrom` before probing a route. The mesh endpoint remains available for LAN discovery even when only LAN logins are permitted.

The deploy account requires a public key from the system-managed key file. SSH rejects other source addresses, including the loopback proxy for public port 443. TTY allocation and forwarding are disabled. [Passwordless sudo](../hosts/tai-lung/deploy-sudo.nix) covers only the Tai Lung deployment's `activate-rs` operations and removal of the deploy-rs confirmation file. Treat this key as root: the account selects the system it activates and belongs to `wheel`, which Nix trusts. A command list does not authenticate the build.

The [first deployment and recovery route](../hosts/tai-lung/README.md) uses `server@ssmirnovd.online:443` with `~/.ssh/server` and strict host key checking. Verify the server host key independently before the first deployment.

Tai Lung's ISP filters inbound TCP/22. The nginx SSH multiplexer lets `server` use port 443. From Gru, use `ssh homelab-tls` or `ssh homelab-443` with the aliases in `~/.ssh/config`. A port change needs the old working SSH route for the transition.

## Tai Lung operator

Use `operator` for routine Sanctum work. The account has a login shell, a locked password and no wheel or journal membership. The browser terminal uses HTTP Basic login `operator` with the existing ttyd password. Connect over the LAN or Tailscale using a hostname that resolves to the corresponding private address. SSH is denied until you [select a dedicated key](#tai-lung-deployment-access) in `access.sshKeys.operator`. SSH and ttyd use the same private networks as deployment. SSH forwarding is disabled. Neither the administrator key nor the deployment key belongs here.

Run `sudo -n -l` for the exact commands. For example:

```sh
systemctl status radarr.service
sudo -n journalctl --no-pager -u radarr.service
sudo -n systemctl restart radarr.service
```

With `access.operatorUnits = true`, [the allowlist](../hosts/tai-lung/operator.nix) grants start, stop, restart and log access for enabled Sanctum units. Use full unit names, including `cockpit.socket` for Cockpit and `seerr.service` for Jellyseerr. Feishin is static content served by nginx. When adding a service, review its privileges and logs before adding its unit. Logs can contain sensitive data. Stopping nginx cuts off public SSH and web access; restarting ttyd disconnects browser sessions. Keep a direct administrative SSH session available. Rex, SOPS and system administration remain with `server`.

## Host secrets

[Host bindings](../hosts/secrets.nix) map host-specific settings to SOPS key names, never values. Keep each encrypted file and its recipient policy under the owning host's `secrets/` directory. A recipient can decrypt the entire file. Do not combine Gru and Tai Lung files or add recipients just to reuse a key name. Service modules still own their default keys, credential delivery and restart policy.

On Tai Lung, Skinem and the Pecunia fetch binding share `shared/proverkacheka/token`. Each bot has its own token under `<service>/telegram/bot-token`. Pecunia uses `shared/telegram/owner-id` for its private chat allowlist and `pecunia/api-token` for HTTP authentication. Do not use the notification chat ID as an authorization rule. The bindings alone do not start a bot or API, install their secrets or grant Fava credentials.

## Sanctum access and services

`sanctum-ttyd` opens a shell as `sanctum.terminalUser` at `terminal.<domain>`. nginx checks HTTP Basic credentials before connecting to the private Unix socket. The `ttyd-auth` unit reads the `ttyd` SOPS secret and writes a password hash under `/run`. Rotate the password after upgrading from the old CLI authentication setup. Old process logs may contain reusable credentials. `sanctum-cockpit` uses PAM and listens on port 9090 by default. Its module leaves the firewall closed on that port. Tai Lung publishes Cockpit publicly but restricts [ttyd](#tai-lung-operator) to private networks. The nginx access list does not restrict direct connections to a backend port. Tai Lung enables the hardware watchdog and reboot on kernel panic.

`sanctum.microbin.maxUploadMiB` defaults to 9. nginx reserves one extra MiB for form data. The encrypted file limit is capped at 256 MiB.

`sanctum-croc`, `sanctum-microbin`, `sanctum-ttyd`, `sanctum-vaultwarden` and `sanctum-skinem` import SOPS themselves. The [Pecunia intake](features/sanctum/pecunia/intake.nix) also needs SOPS credentials when the API or Telegram bot is enabled. Check the credential requirements of each enabled service. [Skinem](features/sanctum/skinem/README.md) provides independent web access with nginx TLS, optional Telegram credentials and read-only Homepage probes. The service defaults to off; its private source comes from the SSH flake input.

Use `sanctum.services.<name>.url` for the public origin. It includes a nonstandard `sanctum.nginx.httpsPort`. The two nginx ports control both listeners and firewall rules, including when SSH uses the HTTPS listener. The SSH backend follows the first OpenSSH listener reachable at 127.0.0.1. An explicit `sshOverTls.sshPort` must select one of those ports. When using HTTP-01 with a different HTTP port, route external port 80 to that listener or choose DNS validation.

`sanctum.microbin.maxUploadMiB` limits files to 9 MiB by default. Its virtual host reserves another MiB for form data. The encrypted file limit stays at most 256 MiB. The Vaultwarden admin UI depends on its existing runtime environment file. Set `sanctum.homepage.networkInterface` and `temperatureSensor` on hosts that expose those Glances metrics.

## Git on Tai Lung

[Sanctum Git](features/sanctum/git/default.nix) uses the existing OpenSSH daemon, not Tailscale SSH. Enable OpenSSH and select a mesh. The module opens no port. It admits only source addresses in `features.mesh.link.prefixes` and requires public key authentication. With no link, sshd denies the git account. The standalone module includes the Tailscale adapter. The login wrapper passes only fetch and push commands for listed names to git-shell. Forwarding, interactive shells and TTYs are disabled.

[Select Git keys](#tai-lung-deployment-access) in `access.sshKeys.git`. The host passes them to `sanctum.git.authorizedKeys`. An empty list grants no access. Each key can read and write every listed repository. The unprivileged `sanctum-git-init` unit initializes empty directories under `/var/lib/git` as bare repositories with initial branch `master`. Removing a name from `sanctum.git.repositories` leaves its data on disk. Back up this directory separately.

Keep GitHub as `origin`. After activation, verify the SSH host key over a trusted channel. Use a separate SSH alias such as `tai-lung-git` pointing to the machine's MagicDNS name on port 22, with user `git`, the matching IdentityFile and IdentitiesOnly yes. Avoid an alias that points to the public endpoint. In the corresponding local repository run `jj git remote add tai-lung git@tai-lung-git:pecunia.git` and `jj git fetch --remote tai-lung`. Use the relative path as shown. Push explicitly to the desired remote. There is no automatic synchronization.

## Rex on Tai Lung

Tai Lung imports [`rex-session`](features/rex-session.nix) and sets `features.rex-session.enable = true` and `features.rex-session.user = "server"` for its personal Rex server. Lingering starts it at boot and keeps it running after logout. The service uses the account's private Unix socket, with no new network listener. From Gru, use `rex-tui -S ssh://server@homelab-tls ls` if `ssh homelab-tls` works, or substitute another working SSH alias. See [connecting to Tai Lung](../packages/rex/README.md#connecting-to-tai-lung) for session and update instructions.

## Browsec on Gru

[Gru](../hosts/gru/default.nix) uses the desktop module from [Browsec Headless](https://github.com/smirnov-daniil/browsec-headless). It applies routing to the Linux account selected by `features.user-account.name`. Other accounts keep their normal routes.

The [Gru adapter](../hosts/gru/bypass.nix) binds credentials only to the active client. Set `services.browsec-headless.desktop.enable = false;` to omit the client, routing services and credential binding. WireGuard and the mesh remain independent. Quickshell shows the controls only when both `/etc/browsec-desktop.json` and the `browsec` command are present. Switching off interception in the panel leaves the client installed.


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

[The optional `sanctum-media-browsec` module](features/sanctum/media/browsec.nix) uses the private [Browsec Headless](https://github.com/smirnov-daniil/browsec-headless) TUN module. It selects Radarr, Sonarr, Lidarr, Prowlarr, Bazarr and Seerr by service UID. This covers all their external TCP connections, including provider and metadata requests. DNS uses HTTPS through the tunnel. Other external UDP is blocked. Loopback connections between services stay local. In split mode sing-box sends TCP to RFC 1918 and IPv6 unique-local addresses directly. qBittorrent, Jellyfin, SSH and Rex are outside the policy. There is no new inbound firewall port. Any local process can use the unauthenticated SOCKS5 listener at `127.0.0.1:14080` while connected.

The six services lose public internet access **as soon as this configuration is activated**, until the first Premium login succeeds. The same restriction applies when Browsec disconnects. The packet filter starts before the six services. If the filter fails, they cannot start, but the host does not enter emergency mode for that failure. Leave in-app proxy settings off, including old HTTP proxies at `localhost:1080`. The standalone Xray service is retired. Browsec runs its own Xray process. No application databases are edited.

### One-time setup on Gru

The pinned client fetches the official [Desktop 1.5.3 package](https://github.com/brwinfo/desktop-release/releases/tag/v1.5.3) and checks the SHA-256 of both the download and `app.asar`. The system closure includes the public profile without installing Electron. Do not copy a Desktop session, account or key to the server.

Check SSH read access to the pinned revisions of all private inputs. From the repository root on Gru, run `sops edit hosts/tai-lung/secrets/secrets.yaml` in a private terminal. Remove the obsolete top-level `xray` entry if present. Add the Premium credentials as **one JSON string** under `browsec/credentials`, not two separate YAML fields:

```yaml
browsec:
  credentials: |-
    {"email":"…","password":"…"}
```

Enter the real values only inside the SOPS editor. Use JSON escapes for quotes and backslashes. Save and commit only the encrypted file. The host build checks that the key exists. `auth.sourceCountry = "ru"` describes Tai Lung's physical network, independent of the exit policy `best:nl,de`.

Follow the [normal preflight and deployment](#tai-lung-normal-operation) from Gru. Systemd loads the root-only secret with `LoadCredential`. Browsec signs in automatically on first startup, reuses its saved session on restart and can sign in once more when the account API rejects an expired session. Changing the SOPS value restarts the daemon but does not replace a valid session.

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

Import [sanctum-media](features/sanctum/media/default.nix) and enable it on a new host with a dedicated Btrfs subvolume and SOPS configured. The module registers all eight services with Sanctum. Nixflix runs the four Arr services, Jellyfin, Seerr and qBittorrent. Bazarr uses the native NixOS module. The eight services share this module. There are no separate Sanctum switches for them.

```nix
{
  imports = [self.nixosModules.sanctum-media];
  sanctum.media = {
    enable = true;
    jellyfinAdmin = "admin";
  };
}
```

[The media layout](features/sanctum/media/layout.nix) supplies service names, paths and ports to the registry, application clients, permissions and backups. It takes each port from the application. For example, set `nixflix.sonarr.config.hostConfig.port`, `nixflix.jellyfin.network.internalHttpPort`, `nixflix.seerr.port` or `nixflix.torrentClients.qbittorrent.webuiPort` to change both the listener and proxy target. The public Seerr name remains `jellyseerr`. Use `sanctum.services.<name>.allowedNetworks` for access restrictions.

Mount a dedicated Btrfs subvolume at `mediaDir` (default `/srv/media`). The startup guard reads `subvol=` from the matching `fileSystems` entry. For an external mount set `sanctum.media.subvolume` to the expected Btrfs path without the leading slash (default `media`). The module creates `music`, `movies`, `tv` and `downloads/torrent/{music,movies,tv,prowlarr,default,temp}` on the same subvolume for hardlinks. Private state goes into `stateDir` (default `/var/lib/sanctum-media`). Check `uids` and `gids` for conflicts. The qBittorrent resume format defaults to `Legacy`. Match `resumeStorage` to an existing profile.

With the default `configureApplications = true`, Nixflix configures accounts, libraries and download clients from the first boot. Configure SOPS entries for `media/{sonarr,radarr,lidarr,prowlarr}/{api,username,password}`, `media/qbittorrent/{username,password,pbkdf2}`, `media/jellyfin/{api,password}` and `media/seerr/api`. The WebUI needs the serialized `@ByteArray(...)` hash for the same password used by API clients. SOPS renders temporary credentials for the Arr clients from the same API keys. Indexer accounts are separate. Repeated configuration can remove undeclared clients and roots. Use a new state directory for a new installation. No approval files or legacy mounts are needed. The [fixture](../tests/_media-fixture.nix) is for isolated tests only.

`devenv shell flake-test sanctum-media-invariants` checks the registry, settings and startup guards. `devenv shell flake-test sanctum-media-vm` runs a Linux VM with synthetic accounts, a separate Btrfs disk and only loopback networking. The VM requires KVM: software emulation can exceed application startup deadlines. If only the local user has KVM access, build and run the same test driver from a devenv shell without changing device permissions or disabling the Nix sandbox:

```bash
src=$(nix eval --impure --raw --expr '(import ./tools/sources.nix).snapshot (toString ./.)')
system=$(nix eval --impure --raw --expr builtins.currentSystem)
work=$(mktemp -d)
nix build --no-write-lock-file "path:$src#checks.$system.sanctum-media-vm.driver" --out-link "$work/driver"
(cd "$work" && ./driver/bin/nixos-test-driver --no-interactive)
```

The VM changes all eight ports, the state directory and the media directory. It starts a new installation, checks API connections, downloads a private test file through loopback and checks the queue after reboot. It also exercises Tai Lung's application settings on synthetic data, checks startup with missing files and wrong mounts, and verifies hardlinks inside the service mount namespaces. It does not search external indexers or activate a host.

### Tai Lung normal operation

Import `sanctum-media-browsec` to include `sanctum-media` with optional routing. Set `sanctum.media.browsec.enable`, select operators and add any local addresses in `sanctum.media.bypass.noProxy`. Set the country and source country on `services.browsec-headless`. To switch routing, disable the Browsec adapter and have the replacement define `sanctum.media.bypass.provider`. It supplies the application proxy URL (`proxy`), the report URL (`probeProxy`), guard and tunnel service names without suffixes (`guard`, `tunnel`), direct CIDRs (`directNetworks`) and optional additional services to monitor (`extraServices`). The adapter must route the search and downloader accounts and enforce isolation before its guard reports ready. Without a provider, Tai Lung disables Music Fetch and leaves Jellyfin and FlareSolverr without proxy variables. Enable `sanctum.media.trackfs` to mount the CUE view. Updaterr uses Nixflix ports and directories when both modules are enabled.

Set `sanctum.updaterr.autoDownload` to allow automatic downloads. When disabled, existing watch rules cannot override it. The web interface can still start a proposed audio download manually. `sanctum.updaterr.addGoblinTrack` allows a verified additional track when another Russian track already exists. Tai Lung enables both. The client writes separate `.ru.mka` and `.Goblin.ru.mka` files, leaving the original video and other audio intact. Reports count saved files and flag partial results.

[Tai Lung](../hosts/tai-lung/default.nix) declares media settings and numeric IDs. Its [service bindings](../hosts/tai-lung/media-services.nix) follow the active account, LAN and enabled services. [Media access and paths](../hosts/tai-lung/media.nix) keep public access limited to an explicit list of media endpoints. Tai Lung sets `configureApplications = false` to retain application accounts, connections and libraries. It uses no Nixflix API configuration units or media SOPS entries. The Arr services use their own `config.xml`. When changing a port or moving storage, update any connections or paths saved inside these applications before switching. Nix does not rewrite user-managed databases. Live switches compare `system.switch.inhibitors` in both generations. A changed saved connection, storage path, owner ID, PostgreSQL data directory or major version can block a switch. Plan a separate migration in that case. Booting directly and switching from a generation without the corresponding field lack this protection. Keep the databases, configuration files and qBittorrent profile in `/var/lib/sanctum-media`. The root-only `.qbittorrent-webui` supplies the login and password hash through systemd. Restic includes it when the media backup is enabled. Keep a second copy off the host. Startup reapplies the managed INI and category settings and reuses the existing queue. The host adds `.enabled` to `sanctum.media.requiredPaths`. It uses `inaccessiblePaths` to hide former directories and `jellyfinAlias` for existing Jellyfin metadata. Keep `.enabled` present on the running system. On recovery, restore and verify state before allowing automatic startup. Removing this marker does not stop running processes.

From Gru, run `devenv --profile tai-lung tasks run flake:deploy-check`, `devenv --profile tai-lung tasks run flake:host` and `devenv shell flake-check` before deployment. The Nix builder needs KVM for the full check. Deploy with `devenv --profile tai-lung shell flake-deploy` after the checks pass.

Scheduled imports can resume immediately. External search needs a [connected Browsec session](#browsec-on-tai-lung). qBittorrent can write downloads, Bazarr can write subtitles under TV and movies, and Jellyfin keeps read-only library access. Each importer needs downloads and its own library on one writable mount for hardlinks. The other two libraries stay read-only. Original application directories and old download paths remain hidden if present. A library file may share an inode with an old download. Editing tags in place changes both names. Check write access to existing artist directories separately.

Check the queue and import one new download. `stat -c '%d:%i %h %n' -- "$download" "$imported"` should show the same device and inode for both files and a link count of at least two.

### Quality profiles and archive extraction

Set `sanctum.media.recyclarr.enable` along with `profileName` and the Sonarr and Radarr TRaSH IDs in `profiles`. Set the timer with `services.recyclarr.schedule`. Managed installations use the native Recyclarr configuration and SOPS. Hosts with application-owned state use their local XML credentials. `sanctum.media.unpackerr.enable` selects the library download categories and leaves the original archives in place.

### Existing application preferences

Only hosts using `configureApplications = false` can opt in to the [startup preferences](features/sanctum/media/preferences.nix). Set `sanctum.media.preferences.applications` to an explicit list. This updates application files and SQLite databases on each service start. At startup Jellyfin's service syncs changed plugin files from the pinned Nixflix catalog. It preserves Jellyfin's writable `meta.json` and other plugin directories. The profile fills in missing audio and subtitle languages. It keeps existing language choices. Sonarr and Radarr apply the preference to `videoProfiles`, which defaults to `Any` and the configured Recyclarr profile when enabled. Seerr takes its managed video library list from Jellyfin. Use `extraVideoLibraries` for existing libraries with other names.

On [Tai Lung](../hosts/tai-lung/default.nix), `sanctum.media.prowlarr.indexers` lists the names and aliases of existing Prowlarr indexers for all content. It does not create indexers. Select keys independently in `prowlarr.flareSolverrIndexers` for the proxy and `musicFetch.albumIndexers` for album searches. Music Fetch searches in the listed order, including aliases. Adding a video indexer does not enable it for music.

When `services.flaresolverr.enable` is set, `sanctum.media.prowlarr.flareSolverrIndexers` selects keys that each match one whole word in an indexer name, ignoring case. Use `video` for `Video Club`, not `video-club`. An indexer inherits the tag from the existing FlareSolverr proxy. Missing or ambiguous matches produce a warning and leave the records untouched. The proxy must have exactly one valid tag. Both `applications` and `flareSolverrIndexers` default to empty lists.

### Yandex Music and optional downloads

Enable `sanctum.media.yandexMusic` with an existing `user` and an optional `schedule`. The timer reads the music library, or the TrackFS view when selected. The interactive `tai-yandex-login` command stores the encrypted credential locally. The export can run without download clients.

`sanctum.media.musicFetch` is a separate opt-in. It requires the export and a guarded routing provider. Set distinct `albumUid` and `soulUid`, `maxAlbums`, `maxTracks` and `reserveGiB` on the host. Zero disables the corresponding downloader. The private downloaders use `qbittorrentPort`, `peerPort`, `soulseekPort` and `soulseekPeerPort`. Completed tracks can still import when the export is missing, empty or older than `maxLikesAgeHours` (36 by default). The worker reports the export error and skips new searches. The application ports come from Nixflix. Use `allowedNetworks` only for local resolver exceptions.

### Media backup

Enable `sanctum.media.backup` and set `sanctum.media.backup.mountPoint` to a separate mounted directory. Restic writes to its `tai-media` subdirectory. [The module](features/sanctum/media/backup.nix) lists the required SQLite databases and adds enabled components. The timer defaults to 03:15 plus up to ten minutes. Restic includes qBittorrent resume data in either storage mode. When present, it includes Jellyfin library definitions, Yandex Music exports and the music download ledger. Recover the ledger before resuming downloads. The `.enabled` marker stays outside the backup. Verify the restored state before recreating it.

Tai Lung stores these backups on the same disk as the library. They cover selected settings and database snapshots. Keep independent copies of the media, the Restic password, host recovery material and credentials, including `.qbittorrent-webui`. A local backup alone cannot recover from disk loss.

### Local monitoring

`sanctum.jellystat`, `sanctum.scrutiny` and `sanctum.uptime-kuma` each have an independent `enable` switch. They listen on loopback. Jellystat uses local PostgreSQL. Scrutiny uses a local InfluxDB instance. Their encrypted credentials stay under `/var/lib/tai-media-keys`. Set `sanctum.displayName` to choose a common label for Feishin, monitors and reports.

Run `tai-kuma-monitors --setup` in a private terminal on first use and `tai-kuma-monitors` afterwards. Run it again after changing a target. Monitors marked `sanctum/<service>` keep their IDs and history across port and label changes. The command pauses disabled targets and resumes only monitors it paused. It refuses ambiguous matches. `sanctum.media.report.enable` writes local reports. Telegram delivery defaults to off.

### Music streaming

[`sanctum-navidrome`](features/sanctum/navidrome/default.nix) and [`sanctum-feishin`](features/sanctum/feishin/default.nix) are separate services in `sanctum`. Enable each with `sanctum.navidrome.enable` and `sanctum.feishin.enable`. With Sanctum nginx enabled, the public names default to `navidrome.<domain>` and `music.<domain>`. Tai Lung publishes both explicitly. New hosts allow only loopback by default. The public Navidrome proxy returns 503 until the local database contains an administrator. The guard checks every ten seconds and closes access again if the administrator disappears or the database cannot be read.

With `sanctum.media` enabled, Navidrome sees the music library read-only. Enabling TrackFS also makes Navidrome wait for its mount. A standalone Navidrome uses the native `services.navidrome.settings.MusicFolder` option. Feishin follows the registered Navidrome domain. Set `services.feishin.settings.SERVER_URL` to point at another server.

### FLAC albums on Tai Lung

For a single-file release, keep `Album.flac` and `Album.cue` together in the qBittorrent `music` category or under `/srv/media/music`. TrackFS also accepts `Album.flac.cue`, embedded CUE text and native FLAC cue sheets. A native index without titles produces numbered tracks. TrackFS can also read 16-bit and 24-bit APE and WavPack images with matching external CUE files. For separate tracks, keep using Lidarr. On startup the Lidarr preferences move enabled FLAC, FLAC 24bit and FLAC-only groups to the preferred end of the `Any` and `Lossless` profiles. Mixed groups stay intact. Other profiles and cutoff IDs stay unchanged.

Jellyfin sees a read-only view at its existing music path. The virtual `CUE Albums` directory (set by `sanctum.media.trackfs.folder`) includes images from `/srv/media/downloads/torrent/music`. Keep those downloads while they are part of the library, even when Lidarr reports a failed import. Run a music library scan after adding an album or wait for the scheduled scan. Changes behind FUSE can go unnoticed by the real-time monitor.

Check `systemctl status trackfs jellyfin` and `journalctl -u trackfs` if the library is unavailable. Navidrome requires the mount. Jellyfin can fall back to the original paths. By default Lidarr requires the read-only view. TrackFS reads the source files and temporarily encodes individual tracks under `/var/cache/trackfs`. The first scan computes exact sizes for seeking. It can take longer than subsequent scans. qBittorrent sees the original filesystem. Lidarr uses that same filesystem outside the album mounts. Protection applies to paths in its mount namespace, not to other hard links to the same files. Do not leave writable links to protected originals in adjacent directories.

For a verified single-image album already split into individual FLAC files, `trackfs-catalog LIBRARY DOWNLOADS ARTIST/ALBUM RELEASE/IMAGE OUTPUT.json` compares the stream properties and PCM digests and saves the names, tags and artwork. Quote paths containing spaces. For a custom CUE folder, pass the same name with `--folder=NAME`. The catalog tool tests the original FLAC streams before recording their metadata. Independently compare decoded samples and check the new view before removing any originals. Keep the release and its CUE file available. Store reviewed catalogs under `/var/lib/sanctum-media/trackfs` with read access for TrackFS. The generated view keeps the existing artist and album paths. A catalog applies to the specific image and track order it verified. Startup checks the catalog structure, paths and track lengths. TrackFS checks the PCM digest when rendering each track, not by decoding the entire library at startup. A mismatch fails that read without exposing the original file for writing.

For releases whose manually split tracks must be kept, put a JSON object in `manual.json` in the same catalog directory. Each entry maps one download folder name to its artist and album path relative to the library. TrackFS omits the corresponding virtual tracks while the library album contains FLAC files.

TrackFS reads non-hidden `*.json` files in the catalog directory on startup. Keep that directory readable by TrackFS even when empty. Use one catalog per `Artist/Album`, with a distinct image and an existing album directory. Keep rejected files and drafts outside that set. Change `sanctum.media.trackfs.folder` if the default `CUE Albums` name already contains other files. Ordinary CUE images need no catalog.

After adding or retiring a catalog, restart `trackfs.service` and `lidarr.service` together. Restart Jellyfin and Navidrome in the same transaction if they use the view, so they release the old mount. No Nix rebuild is needed. Check `journalctl -u trackfs -u lidarr` and `/run/trackfs/albums.json`, then rescan the artist. To undo the change, restore the previous catalog files and repeat the restart. Removing a catalog makes its original directory writable again. Keep the artist root writable for ordinary imports and disable automatic retagging or upgrades for virtual albums.

With `sanctum.media.trackfs.strictLidarr = true` (default), an unreadable catalog directory, rejected JSON, missing mount or failed namespace setup prevents Lidarr from starting. Fix the cause and restart both services. For the less strict policy, set `sanctum.media.trackfs.strictLidarr = false;` in the host configuration and apply the configuration through the normal deployment process. Lidarr still mounts valid entries when possible, but rejected albums or even the entire original library may be writable if protection fails. In this mode TrackFS retries do not restart Lidarr. After a failure, restart Lidarr explicitly to pick up the recovered mount or switch to originals. Return to strict mode by removing the override.

## Pecunia

The standalone module defaults to Fava only when enabled. Tai Lung also enables `sanctum.pecunia.api` and `sanctum.pecunia.bot`. Both run even without a ledger. They share the unencrypted SQLite archive in `/var/lib/pecunia-inbox` (root:pecunia-inbox, 2770, database 0660). Stop both writers before backing up the directory. Neither imports drafts into the ledger or requests receipt details online. Do not copy the archive into the flake.

`pecunia-api` binds to `127.0.0.1:5018` and only receives the API token. `pecunia-bot` uses outbound Telegram long polling with a dedicated bot token and numeric personal user ID. Remove any webhook on that bot before starting it. Both use `LoadCredential` under separate users. Fava has neither inbox access nor credentials.

For [iPhone shortcuts](../packages/pecunia/README.md), enable MagicDNS and HTTPS certificates in the tailnet, allow the phone to reach Tai Lung on TCP 9444 and check that this Serve port is unused. Public certificate logs can reveal the machine DNS name. Tai Lung requests port 9444 only with an active mesh. The [Tailscale adapter](features/mesh-tailscale.nix) runs `pecunia-https` using foreground Tailscale Serve, without Funnel or nginx. Another mesh must provide `features.mesh.link.privateHttps` for the requested port or evaluation fails. It receives `name`, `port`, the loopback `url` and backend `unit` and returns the systemd service definition. Set `sanctum.pecunia.api.tailnetPort = null` to keep only loopback. After activation check `systemctl is-active pecunia-api pecunia-bot pecunia-https` and confirm `tailscale serve status` shows the expected tailnet-only URL and backend. An unauthenticated request to `/v1/receipts` should return 401.

[Tai Lung](../hosts/tai-lung/default.nix) enables [Pecunia](features/sanctum/pecunia/default.nix). Other hosts default to off. Fava runs read-only on 127.0.0.1:5017 (`sanctum.pecunia.port`). There is no nginx route or firewall opening. Local processes on the host can read the reports without authentication. Use only on a trusted host.

Provision a trusted Beancount ledger separately from the flake. Install `main.beancount` and its includes in `/var/lib/pecunia` as root:pecunia, mode 0640 (directories 0750). Keep statements, receipt originals and tokens elsewhere. Back up the ledger separately. Without the main file systemd skips the unit. After provisioning, start `pecunia.service`; it checks the ledger with `bean-check` before starting Fava. Only install reviewed files: Beancount plugins can run code.

For remote viewing, use an account allowed to forward ports, not the deployment account. Forward local 127.0.0.1:5017 to the host's 127.0.0.1:5017 over SSH and open http://127.0.0.1:5017 locally.

## Add a Sanctum service

To add Prometheus, create `nixos/features/sanctum/prometheus/default.nix`:

```nix
import ../_service.nix "prometheus" ({
  cfg,
  lib,
  ...
}: {
  registry = {
    port = lib.mkDefault 9095;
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

`_service.nix` exports `sanctum-prometheus` and contributes its name to [the aggregate](features/sanctum/aggregate.nix) and the standalone and enabled checks. No central list needs editing. Only add an entry to `sanctumFixtures` in [tests/nixos-modules.nix](../tests/nixos-modules.nix) if the enabled check needs extra setup, such as a user or an encrypted SOPS file.

```sh
devenv shell flake-test nixos-inventory
devenv shell flake-test nixos-module-sanctum-prometheus
devenv shell flake-test nixos-enabled-sanctum-prometheus
devenv shell flake-test nixos-aggregate-sanctum
devenv shell flake-test sanctum-invariants
```

Registration leaves the service off. On a host that imports `sanctum`, set `sanctum.prometheus.enable = true;` to run it. A host can also import `sanctum-prometheus` alone. Enable `sanctum.nginx` and `sanctum.homepage` separately for the proxy and dashboard, importing those leaves too if the host does not use the aggregate. The example uses port 9095 to avoid Cockpit's 9090 and restricts nginx access to the tailnet range.

### Service interface

[`_service.nix`](features/sanctum/_service.nix) exports `nixosModules.sanctum-<name>`, imports `sanctum-core` and adds `sanctum.<name>.enable`. The callback receives `cfg` (the service's options), `sanctum` (all Sanctum settings), the NixOS `config`, `lib`, `pkgs`, `name`, `inputs`, `self` and the [HTTP helpers](features/sanctum/_http.nix). Use `imports` for prerequisites, `options` for service settings and `description` for the enable option. The helper applies `config` and `registry` only when enabled. Keep package overrides, credentials and upstream NixOS settings in the leaf.

- For HTTP, `registry` creates an enabled [`sanctum.services.<name>`](features/sanctum/_core-options.nix) entry with domain `<name>.<sanctum.domain>`. [nginx](features/sanctum/nginx/default.nix) proxies to the loopback address on `registry.port`, which must be nonzero. The default allows loopback. `allowedNetworks = []` grants public access. A registered leaf aliases `domain`, `allowedNetworks` and, for services with a port, `port` to the registry. Set the value once. Media applications take their ports from Nixflix. [Homepage](features/sanctum/homepage/default.nix) lists entries with `homepage.enable = true` and monitors the HTTPS link unless `siteMonitor` overrides it. See [Updaterr](features/sanctum/updaterr/default.nix) for an example.
- For a custom virtual host, set `registry.reverseProxy = false`, use `http.secure` for TLS, `http.access` for network rules and `http.proxy` for headers. Skinem requires Sanctum nginx and enables it by default, uses [its own routes](features/sanctum/skinem/virtual-host.nix) and registers a separate health URL and widget. All enabled entries need distinct domains. nginx also reserves the base domain and the SSH-over-TLS name when configured.
- For raw TCP or infrastructure, omit `registry`. Declare additional local TCP listeners in `sanctum.tcpPorts.<name>` so the host can report conflicting ports during evaluation. [Croc](features/sanctum/croc/default.nix) configures its own ports and firewall. Like [ttyd](features/sanctum/ttyd/default.nix), it imports SOPS itself and passes secrets through systemd credentials. Never put secret values in the registry.

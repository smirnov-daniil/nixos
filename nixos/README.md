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

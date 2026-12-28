# Что экспортирует flake

[Как пользоваться каталогом и обновлять его](README.md#каталог). Список описывает конфигурацию в репозитории, а не состояние работающих машин. Разделы Sanctum перечисляют включённые записи реестра, а не все службы systemd.

## nixosConfigurations

`aku`, `gru`, `lich`, `tai-lung`

## openwrtConfigurations

`slade`

## openwrtModules

`slade-configuration`, `slade-hardware`

## deploy.nodes

`tai-lung`

## modules.nixos

`access`, `appearance`, `apps`, `browser`, `chromium`, `deploy-rs-initiator`, `desktop-components`, `desktop-session`, `display-mirror`, `environment`, `foot`, `ghostty`, `gtk`, `intel`, `mako`, `mesh-tailscale`, `net`, `nh-clean`, `niri`, `nix`, `panel`, `personal`, `pipewire`, `quickshell`, `solaar`, `system`, `terminal`, `umbriel`, `user-account`, `vm`, `wireguard`, `wsl`, `wsl-no-wifi`, `zen`

## nixosModules

`aku`, `aku-configuration`, `aku-hardware`, `base`, `browsec`, `deploy-rs`, `deploy-rs-initiator`, `deploy-rs-server`, `gru`, `gru-configuration`, `gru-hardware`, `lich`, `lich-configuration`, `lich-hardware`, `mesh`, `net`, `nh-clean`, `nix`, `preferences`, `rex`, `rex-session`, `sanctum`, `sanctum-cockpit`, `sanctum-core`, `sanctum-croc`, `sanctum-feishin`, `sanctum-git`, `sanctum-homepage`, `sanctum-jellystat`, `sanctum-media`, `sanctum-media-browsec`, `sanctum-microbin`, `sanctum-navidrome`, `sanctum-nginx`, `sanctum-pecunia`, `sanctum-scrutiny`, `sanctum-skinem`, `sanctum-ttyd`, `sanctum-updaterr`, `sanctum-uptime-kuma`, `sanctum-vaultwarden`, `tai-lung`, `tai-lung-configuration`, `tai-lung-hardware`, `user-account`

## wrappersModules

`jjui`, `niri`, `which-key`

## Sanctum: tai-lung

`bazarr`, `cockpit`, `feishin`, `homepage`, `jellyfin`, `jellyseerr`, `lidarr`, `microbin`, `navidrome`, `prowlarr`, `qbittorrent`, `radarr`, `skinem`, `sonarr`, `ttyd`, `updaterr`, `vaultwarden`

## packages.x86_64-linux

`bat`, `bat-man-pager`, `batfd`, `batgrep`, `batman`, `battail`, `batwatch`, `browsec`, `completions`, `deploy-rs`, `desktop`, `environment`, `fzf`, `fzf-files`, `fzf-history`, `ghostty`, `git`, `gru-icons`, `helix`, `jjui`, `jujutsu`, `kakoune`, `microbin-nord`, `nh`, `niri`, `nix-check-bin`, `oh-my-posh`, `pecunia`, `pi`, `pi-unwrapped`, `quickshellWrapped`, `rd05-build-env`, `rd05-defconfig`, `rd05-deploy-preview`, `rd05-downloads`, `rd05-firmware`, `rd05-home-example`, `rd05-home-lan`, `rd05-lab`, `rd05-net-test`, `rd05-prepare`, `rd05-release`, `rd05-slade`, `rd05-source`, `rex`, `rex-tui`, `sanctum-music`, `shell-completions`, `skinem-server`, `slade-deploy-test`, `slade-firmware`, `slade-prepare`, `terminal`, `trackfs`, `tuicr`, `tuicr-agent-review`, `updaterr`, `zen-browser`, `zen-browser-plain`, `zsh`, `zsh-histdb`

## checks.x86_64-linux

`aku`, `bat-integrations`, `bat-theme`, `deploy-activate`, `deploy-schema`, `desktop-actions`, `desktop-login-vm`, `documentation`, `editor-choice`, `environment-bundle`, `environment-completions`, `gru`, `gru-browsec`, `gru-desktop`, `gru-disko`, `gru-host-data`, `helix`, `jj-prompt`, `kakoune-workflow`, `lich`, `module-compatibility`, `navidrome-public`, `nixos-aggregate-base`, `nixos-aggregate-deploy-rs`, `nixos-aggregate-sanctum`, `nixos-host-data`, `nixos-inventory`, `openwrt-slade`, `pecunia`, `pi-runtime`, `quickshell-config`, `quickshell-network`, `quickshell-session`, `quickshell-wifi-vm`, `rd05-lab`, `rd05-release`, `rex-load-segments`, `rex-pam-runpath`, `rex-runs`, `rex-session`, `rex-ssh-guard`, `rex-terminfo`, `rex-tui`, `sanctum-git-vm`, `sanctum-invariants`, `sanctum-media-invariants`, `sanctum-media-vm`, `sanctum-ttyd-vm`, `shell-scope`, `skinem-credentials`, `skinem-gateway`, `skinem-invariants`, `skinem-probes`, `tai-lung`, `tai-lung-disko`, `tai-lung-invariants`, `tai-lung-kuma`, `tai-lung-media-extras`, `tai-lung-media-preferences`, `tai-lung-music-fetch`, `tai-lung-settings`, `tai-lung-toplevel`, `tai-lung-yandex-music`, `theme`, `trackfs`, `trackfs-vm`, `tuicr-agent-review`, `umbriel-session-vm`, `updaterr`, `vcs-config-precedence`, `wsl-network`, `zsh-history`

### Проверки модулей

`nixos-module-access`, `nixos-module-appearance`, `nixos-module-apps`, `nixos-module-browsec`, `nixos-module-browser`, `nixos-module-chromium`, `nixos-module-composition`, `nixos-module-deploy-rs-initiator`, `nixos-module-deploy-rs-server`, `nixos-module-desktop-components`, `nixos-module-desktop-session`, `nixos-module-display-mirror`, `nixos-module-environment`, `nixos-module-foot`, `nixos-module-ghostty`, `nixos-module-gtk`, `nixos-module-intel`, `nixos-module-mako`, `nixos-module-mesh`, `nixos-module-mesh-tailscale`, `nixos-module-net`, `nixos-module-nh-clean`, `nixos-module-niri`, `nixos-module-nix`, `nixos-module-panel`, `nixos-module-personal`, `nixos-module-pipewire`, `nixos-module-preferences`, `nixos-module-quickshell`, `nixos-module-rex`, `nixos-module-rex-session`, `nixos-module-sanctum-cockpit`, `nixos-module-sanctum-core`, `nixos-module-sanctum-croc`, `nixos-module-sanctum-feishin`, `nixos-module-sanctum-git`, `nixos-module-sanctum-homepage`, `nixos-module-sanctum-jellystat`, `nixos-module-sanctum-media`, `nixos-module-sanctum-media-browsec`, `nixos-module-sanctum-microbin`, `nixos-module-sanctum-navidrome`, `nixos-module-sanctum-nginx`, `nixos-module-sanctum-pecunia`, `nixos-module-sanctum-scrutiny`, `nixos-module-sanctum-skinem`, `nixos-module-sanctum-ttyd`, `nixos-module-sanctum-updaterr`, `nixos-module-sanctum-uptime-kuma`, `nixos-module-sanctum-vaultwarden`, `nixos-module-solaar`, `nixos-module-system`, `nixos-module-terminal`, `nixos-module-umbriel`, `nixos-module-user-account`, `nixos-module-vm`, `nixos-module-wireguard`, `nixos-module-wsl`, `nixos-module-wsl-no-wifi`, `nixos-module-zen`

### Проверки включённых модулей

`nixos-enabled-browsec`, `nixos-enabled-deploy-rs-initiator`, `nixos-enabled-deploy-rs-server`, `nixos-enabled-display-mirror`, `nixos-enabled-mesh`, `nixos-enabled-rex`, `nixos-enabled-rex-session`, `nixos-enabled-sanctum-cockpit`, `nixos-enabled-sanctum-croc`, `nixos-enabled-sanctum-feishin`, `nixos-enabled-sanctum-git`, `nixos-enabled-sanctum-homepage`, `nixos-enabled-sanctum-jellystat`, `nixos-enabled-sanctum-media`, `nixos-enabled-sanctum-media-browsec`, `nixos-enabled-sanctum-microbin`, `nixos-enabled-sanctum-navidrome`, `nixos-enabled-sanctum-nginx`, `nixos-enabled-sanctum-pecunia`, `nixos-enabled-sanctum-scrutiny`, `nixos-enabled-sanctum-skinem`, `nixos-enabled-sanctum-skinem-credentials`, `nixos-enabled-sanctum-ttyd`, `nixos-enabled-sanctum-updaterr`, `nixos-enabled-sanctum-uptime-kuma`, `nixos-enabled-sanctum-vaultwarden`, `nixos-enabled-solaar`, `nixos-enabled-vm-admin`, `nixos-enabled-vm-disabled`, `nixos-enabled-wireguard`

# Rex

`packages.rex` uses the official proprietary Rex 1.0.1 binary flake, pinned in
`flake.nix` and `flake.lock`. `packages.rex-tui` packages only the terminal client
from the MIT-licensed [rex-ox 1.2.0 release](https://github.com/zzwong/rex-ox/releases/tag/v1.2.0),
with fixed archive hashes and the upstream license/third-party notices retained.
The GUI is not installed. Both packages are included in `packages.environment`.
Ghostty opens the normal login shell without automatically entering tmux.
Tmux and its `mux` helpers are no longer added directly to the environment;
their package definitions and configuration are retained for optional use.
Existing ccmux/review integrations remain tmux-specific, not Rex integrations.

## Personal server

For a local desktop server, run these explicitly from Ghostty. For the managed server on Tai Lung, [connect over SSH](#connecting-to-tai-lung) instead.

```bash
rex server start
rex-tui create work
```

The personal server uses a local Unix socket, not an exposed TCP port. `rex-tui`
includes the packaged Rex CLI and OpenSSH on its PATH. Its default prefix is
`Ctrl+]`; press the prefix, then `?` for help or `d` to detach. Reattach with:

```bash
rex-tui ls
rex-tui attach work
```

Session state is stored in `$XDG_STATE_HOME/rex` (normally
`~/.local/state/rex`). Rex restores saved sessions when its server starts again;
this is not preservation of live processes across a reboot. Agents need their
own program-resume integration to reopen the exact conversation. Pi's native
integration can report its session; this packaging does not install Claude/Codex
hooks, agent skills, trust rules, or migrate tmux sessions.

Boot startup is a separate, optional user action:

```bash
rex server install
```

On Linux this enables a user socket/service and attempts to enable account
lingering. Use `rex server install --user` for login-only startup instead.
Neither command is run by the flake, shell entry, or tests. See
`rex server uninstall --help` to remove that registration. When changing the
packaged Rex version, check the installed unit's executable path and re-run the
installer if it still references an older Nix store path.

`rex server stop` saves sessions but ends their running programs; it is not a
client detach command. Do not stop a server with active work just to test a new
package.

## Connecting to Tai Lung

NixOS manages `rex.service` for `server` on Tai Lung. Do not run `rex server install` or start a second server there. If you have a manual installation, check `systemctl --user cat rex.service` and `systemctl --user status rex.socket` before switching: a unit in your home directory can override the NixOS unit.

On Gru, use an SSH alias that already reaches Tai Lung as `server`, for example `homelab-tls` or `homelab-443`. Check the service and list existing sessions first:

```bash
ssh homelab-tls 'systemctl --user status rex.service --no-pager'
remote=ssh://server@homelab-tls
rex-tui -S "$remote" ls
rex-tui -S "$remote" create work
```

Create `work` only once. Press `Ctrl+]`, then `d` to detach. To return to the same shell, run `rex-tui -S "$remote" attach work`. SSH authenticates as `server` and connects to the private socket under `/run/user/$UID/rex/`. No extra port is needed.

The user manager starts at boot, even before the first SSH login. Systemd restarts Rex after it exits. An ordinary configuration switch leaves a running Rex process alone. To pick up a new binary, save your work first and plan a reboot or an explicit service restart. Both end live programs; only saved session state can be restored.

## Optional NixOS system service

`nixosModules.rex` re-exports the upstream NixOS module. It is not imported by any
host or aggregate. Explicitly importing it does not enable the service:

```nix
{
  imports = [self.nixosModules.rex];
  services.rex.enable = true;
}
```

This creates a **system server under the `rex` account**, using
`/run/rex/server.sock` and `/var/lib/rex`, rather than the personal server above.
It is not the recommended way to run agents in your own home directory. Socket
access grants command execution as the service account; do not broaden access
or enable TCP listeners casually. The upstream module exposes
`services.rex.package`, socket permissions, and other service options.
Enabling the service also adds Rex's system-wide SSH client configuration
include, even with `services.rex.installClient = false`; importing the disabled
module does not. This guard prevents sending `TERM=xterm-rex` to SSH hosts that
do not have its terminfo entry.

## Build and update

```bash
devenv shell flake-build rex
devenv shell flake-build rex-tui
devenv test
```

The package checks include upstream Rex binary/terminfo checks, rex-tui startup,
and an isolated Unix-socket integration test: the client lists a session, two
panes are created, and their identity/layout must survive a clean server restart.
Tests use temporary home/config/state/runtime directories, not your personal
server. A test-only `getent` fixture supplies a valid login shell instead of the
Nix build account's `/noshell`; real account files are never changed. NixOS checks
evaluate the module both disabled and enabled.

`devenv test` evaluates these flake checks but does not execute them. Use
`devenv shell flake-test rex-session` for the Unix-socket integration test or
`devenv shell flake-test --list | rg '^rex-'` to find the other Rex checks.
`devenv --profile full test` also builds unrelated checks and can be costly.

To update Rex, change the versioned URL in `flake.nix`, then run
`devenv shell nix flake update rex`. To update rex-tui, change its version and
both platform archive hashes in `default.nix`. The repository currently targets
`x86_64-linux`; the aarch64 archive is pinned but not runtime-tested here.

References: [Rex installation](https://www.superlogical.com/rex/docs/linux/installation),
[server modes](https://www.superlogical.com/rex/docs/linux/server-modes),
[session restore](https://www.superlogical.com/rex/docs/features/session-restore),
[rex-tui](https://github.com/zzwong/rex-ox/blob/v1.2.0/docs/terminal-client.md).

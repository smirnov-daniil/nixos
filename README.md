# Modular Nix configuration

**[Руководство для пользователей](docs/README.md)** · [Каталог flake](docs/catalog.md) · [Деплой Tai Lung](hosts/tai-lung/README.md) · [Правила для агентов](AGENTS.md)

This is the development guide for the NixOS flake. Start with the [host and task guide](docs/README.md) for daily use. To change the repository, see [architecture](#architecture), [change rules](#change-rules), [packages](#package-map), [NixOS services](nixos/README.md) and [validation](#validate-changes).

## Development environment

Use Nix with flakes enabled and devenv 2.3.1 or newer. The standard CLI environment includes devenv. To bootstrap it without rebuilding your system:

```bash
cd ~/flake
source_path=$(nix eval --impure --raw --expr '(import ./tools/_sources.nix).snapshot (toString ./.)')
nix run --inputs-from "path:$source_path" nixpkgs#devenv -- shell
```

Once the CLI is installed, use `devenv shell`, or run `devenv allow` once in the project root to trust native auto-activation. The wrapped zsh includes `eval "$(devenv hook zsh -- --no-tui)"`; add the same hook to other zsh configurations if needed. The hook starts a subshell at the resolved project root, even when entered from a nested repository, and returns to the outer shell when you leave the project. Shell entry provides Nix tooling (`nixd`, Alejandra, Statix, deadnix), Jujutsu, and the commands below. It does not format files, install Git hooks, decrypt secrets, evaluate hosts, or activate a system.

```bash
devenv test                         # format, workflow regression tests, whole-flake evaluation
devenv tasks run flake:format        # format repository Nix files
devenv tasks run flake:eval          # evaluate without building checks
devenv shell flake-test --list       # list check names for the current system
devenv shell flake-test sanctum-invariants
devenv --profile full test          # also build all flake checks; potentially expensive
devenv shell flake-build environment # build one package
devenv shell rd05-prepare            # check OpenWrt inputs without compiling firmware
devenv shell rd05-net-test           # isolated LAN, router and upstream on Linux
devenv shell rd05-firmware           # local build only, x86_64 Linux, >60 GiB free
devenv --profile gru tasks run flake:host # build Gru, never switch it
```

`flake-test --list` prints one check name per line without building checks. `flake-test NAME` builds only `checks.<system>.NAME` and its dependencies, with the result at `.devenv/builds/check-NAME`. Use the bare name, for example `pi-runtime`, `kakoune-workflow` or `nixos-enabled-sanctum-ttyd`. Some checks, including `tai-lung-toplevel` and `tai-lung-invariants`, require an entire system build. `flake-check` builds all checks.

Inside the shell, `flake-fmt [--check]`, `flake-eval`, `flake-test`, `flake-check`, `flake-build PACKAGE`, and `flake-host HOST` are available directly. Each `hosts/<name>/default.nix` creates a devenv profile that selects the default host for `flake-host`. An explicit argument overrides the profile. `flake-host` builds a NixOS toplevel or the explicitly supported `slade-firmware` for Slade. Other OpenWrt hosts can be evaluated but have no firmware target. `rd05-firmware` is a lab image, never a host target. Profiles can be combined, for example `devenv --profile gru --profile full shell`. Build result links live in `.devenv/builds/`.

Checks and builds use a filtered source snapshot. An explicit `FLAKE_SKINEM_SOURCE` applies the same filter to an absolute local checkout, including for deployment. Unset it to use the locked revision. It includes new/uncommitted sources and `.sops.yaml`, but excludes VCS metadata, `.devenv`, `.direnv`, local overrides, `.env` and `.env.*`, build result links, `.tasks` and `node_modules`. The filter also skips hidden files and directories except `.github`, `.gitignore`, SOPS policies under `secrets/`, and declared project resources. Under `.pi/`, `.agents/` and `.claude/`, only project resources listed in `tools/_sources.nix` are included (such as skills and handwritten Claude commands). Keep plaintext credentials outside the source tree; this filter is not a general secret scanner. `devenv.local.nix` and `devenv.local.yaml` are ignored personal overrides. No services or containers are needed for maintaining this repository, so use `devenv shell` and tasks, not `devenv up`.

Whole-flake evaluation and builds need SSH read access to `smirnov-daniil/tributum` (`skinem`), `smirnov-daniil/browsec-headless` and `smirnov-daniil/pecunia`, or the locked Git trees already in the Nix store. Devenv does not provide credentials. Activation and deployment remain explicit operations described below.

After changing the root `nixpkgs` input in `flake.lock`, run `python3 tools/sync_nixpkgs.py` and commit `devenv.yaml` and `devenv.lock` with it. The script copies the locked revision and metadata offline, without updating other inputs. `devenv --profile ci test` checks agreement. `devenv update` alone does not update the NixOS flake. Official references: [profiles](https://devenv.sh/profiles/), [tasks](https://devenv.sh/tasks/), and [auto-activation](https://devenv.sh/auto-activation/).

The minimum supported devenv version is set in [devenv.yaml](devenv.yaml). Check that file before diagnosing a version mismatch.

### Deployment

See [Deploying Tai Lung from Gru](hosts/tai-lung/README.md) for normal deployment, first activation, recovery and direct LAN commands.

Select `tai-lung` (NixOS via deploy-rs) or `slade` (OpenWrt, deployed only from Gru) by name or with `devenv --profile HOST`. A profile only selects a target. It does not enable SSH access.

| Command | Tai Lung | Slade |
| --- | --- | --- |
| `flake-build HOST` | Build the NixOS system | Build the unsigned-for-release firmware locally (large build, use Gru) |
| `flake-deploy-check HOST` | Evaluate the activation derivation | Evaluate the router profile derivation |
| `flake-deploy-route HOST` | Probe the route | Check the installed Slade profile over SSH without requesting SOPS credentials |
| `flake-deploy HOST` | Activate NixOS | Apply DHCP, DNS, firewall, port forwards, wireless and credentials, not firmware |

Run these via `devenv shell`. Both deploy commands apply immediately. See [Slade deployment](packages/rd05/slade/deploy.py) and the RD05 section below for prerequisites. The following deploy-rs examples and routing options are specific to Tai Lung.

Run Slade route checks, settings deployments and firmware upgrades on Gru. From another device, use `ssh -a ds2@gru` over Tailscale, then `cd ~/flake`. The client connects directly to Slade. Gru can apply settings over Wi-Fi if the wireless configuration stays unchanged. Changing wireless settings or installing firmware requires a direct connection over `eno2`. Builds, offline tests and `flake-deploy-check` do not require Gru.

For subsequent Slade releases only, run `devenv shell flake-upgrade slade SIGNED_IMAGE` to verify the signature, compare the embedded profile, and run `sysupgrade -T -n` in RAM. Supply a separately signed file, not the build output. Only `devenv shell -- flake-upgrade slade SIGNED_IMAGE --apply` requests a flash write, via Gru Ethernet, in an interactive terminal. This uses `sysupgrade -n` without a settings backup. Do not rely on preservation or erasure of the separate overlay. Keep recovery access and backups; there is no firmware rollback. After reboot, press Enter to check the boot ID and ROM settings over trusted SSH. If trust changes, verify the new key independently. Check live settings separately. Do not use this command for the first transition from Et3rix.

```bash
# Local preflight only: evaluate the target and activation derivation, no SSH/build.
devenv --profile tai-lung tasks run flake:deploy-check

# Explicit deployment after OpenSSH setup. No confirmation prompt.
devenv --profile tai-lung shell flake-deploy

# An explicit node argument overrides the selected host profile.
devenv shell flake-deploy tai-lung
```

`flake-deploy-check [NODE]` reports the configured hostname, SSH user, SSH options, interactive sudo setting and activation derivation. It validates local evaluation, not connectivity, credentials, or the health of the remote server. `flake-deploy [NODE]` uses the same filtered working-tree snapshot and the `deploy-rs` package exported by this flake, pinned through `flake.lock`. It selects only `NODE.system`, preserves upstream pre-build checks and rollback behavior, and proceeds without a confirmation prompt. Unlike preflight, deployment builds checks and the system, copies its closure over SSH, and activates it; this can take substantial time and disk space.

`devenv --profile tai-lung shell flake-deploy-route` probes the route without deploying. It uses the active mesh endpoint and the provider’s direct IPv4 probe (currently `tailscale ping`). A direct private IPv4 address on a connected Ethernet or Wi-Fi subnet enables `--fast-connection true` automatically. SSH stays on the mesh while the initiator copies missing paths instead of asking the destination to fetch substitutes. A missing or failed probe, relay, public address or routed subnet leaves normal transfers in place. Without a matching mesh endpoint, automatic routing stops. Choose `--lan IP` or `--ssh` explicitly.

Use `flake-deploy-route --ssh` to print the public SSH route without connecting.

For direct LAN OpenSSH, use `flake-deploy-route --lan` with a provider that can discover a direct address or `flake-deploy-route --lan 192.168.1.20` to supply one explicitly (example only). This mode checks the on-link route and opens a TCP connection to the configured SSH port. It does not authenticate. Replace `flake-deploy-route` with `flake-deploy` only for an approved activation. `--lan` preserves the private profile’s user, key and sudo policy, checks the host key against the LAN IP in `known_hosts` and enables fast transfers. It never falls back to another address. Without a host profile, append `tai-lung` after the options.

Deployment limits local build parallelism to 75% of the available CPUs reported by `nproc`, rounded down with a minimum of one core. It runs one derivation at a time and passes the core budget to both the deploy-rs client build and its Nix subprocesses, including pre-build checks. For 32 available CPUs, this means `--max-jobs 1 --cores 24`. This is a builder parallelism limit (`NIX_BUILD_CORES`), not a hard CPU-time quota; builders must honor it. Other build commands and evaluation-only preflight are unchanged. To use new settings, restart a deployment during its build phase; completed store outputs are reused, but the interrupted derivation builds again. Do not interrupt activation or rollback blindly.

Deployment is disabled when `CI` or `GITHUB_ACTIONS` is set. It is not a task, shell-entry hook, or dependency of any test. Only interactive sudo (including `--ssh`) requires terminal stdin/stdout. Without a terminal, SSH authentication and verified host keys must already be available. Agents must obtain one-time approval for the specific host and revision in chat before running the command. With the Claude profile active, preserve it: `devenv --profile claude --profile tai-lung shell flake-deploy` (only after explicit approval to deploy).

Tai Lung uses OpenSSH over Tailscale or LAN. Until [dedicated keys are configured](nixos/README.md#tai-lung-deployment-access), the profile uses `server` with interactive sudo. Only `server` can deploy through the public SSH route. Treat deployment keys as root credentials.

### Claude Code

The optional `claude` profile provides the pinned Claude Code CLI and the native devenv integration:

```bash
devenv --profile claude shell claude
devenv --profile claude --profile gru shell claude
```

Authenticate in Claude Code using your own account or externally supplied credentials. The profile does not configure a token, a model, or an external MCP server. Only the `claude-code` package is allowlisted as unfree; the default shell and CI do not install it.

Two project commands are generated:

- `/flake-check`: formatting checks, workflow tests, and whole-flake evaluation without building systems.
- `/flake-format`: format Nix sources and review the Jujutsu diff.

`CLAUDE.md` imports the shared jj workflow and approval rules from [AGENTS.md](AGENTS.md). Generated Claude permissions also ask before commands such as `nh`, `nixos-rebuild`, `deploy`, `flake-deploy`, `sudo`, and `ssh`; permission bypass is disabled. These are application-level safeguards, not an OS sandbox or a complete parser for arbitrary shell wrappers. No blanket shell permission or automatic edit hook is installed.

Settings and command symlinks under `.claude/` are generated from `tools/_claude.nix`, ignored by VCS, and excluded from build snapshots. Personal `.claude/settings.local.json` is neither read by Nix nor overwritten. Do not edit the generated files directly. Devenv removes its generated symlinks on the next shell entry without the profile, so preserve `--profile claude` in nested invocations, including `devenv --profile claude test`.

### Terminal workspace

Ghostty opens a login shell. Kakoune is the default `$EDITOR`. The [editor default](packages/environment.nix) is shared by the standalone environment and desktop packages. Both editors remain installed. They share [editor settings](packages/_editor-settings.nix) for colors, Nix tooling and the file picker, save and quit keys.

In Kakoune under Rex, `Space Space` opens the file picker in a split below the editor. `Space b` switches buffers and `Space /` searches project contents. Press Enter to open a result or Esc to return to the editor.

The personal profile keeps nano installed without setting a system-wide `EDITOR`.
The CLI bundle supplies `EDITOR`, `MANPAGER` and `MANROFFOPT` only when unset and
leaves `SHELL` to the login environment. Project commands precede `~/.local/bin`,
then bundle tools and the inherited PATH. A nested shell keeps that order.
When starting directly inside a project, the bundle uses the devenv profile's
`bin` as the boundary. Without a known boundary in an active Nix shell, it
keeps the existing PATH first to avoid hiding project tools.

The wrapped zsh aliases `c` to `clear`. Trust a project once with `devenv allow`;
its environment also applies to nested repositories. The native hook does not
re-enter an already active devenv shell. Project packages' zsh completions are
refreshed after PATH changes. After rebuilding, start a fresh login shell. Native activation prefers the
installed login-shell executable: launching a staged `bin/zsh` alone can still
spawn an old subshell. Existing editor processes retain their original environment.

Zsh reads package completions from both `share/zsh/site-functions` and
`share/zsh/vendor-completions`. The bundle generates Rex and SecretSpec
completions at build time. [Local adapters](packages/shell-completions.nix)
cover tools such as Pi and jjui. Codex and Claude are optional: their adapters
query the installed CLI on Tab, not when starting the shell. A project can
override a completion by adding a package's `bin` to the front of PATH.
Changing the completion directories invalidates loaded project functions.
Project files must work as Zsh autoload functions. The wrapper adapts
registration-only scripts in the bundle at build time, not scripts supplied
by a project. It neither reads nor writes a shared `.zcompdump`.

The bundle registers file completion only where no more specific handler
exists. This covers the fzf plugin shortcuts, cliphist launchers, imv commands,
`brightnessctl`, `c_rehash`, `compare`, `conjure`, `devenv-proxy`,
`devenv-run-tests`, `ffplay`, `ffprobe`, `file`, `funzip`, `fzf-share`,
`fzf-tmux`, `genactions`, `git-credential-netrc`, `git-http-backend`,
`git-jump`, `magick`, `magick-script`, `microfetch`, `mount.fuse.sshfs`,
`mount.sshfs`, `nix-check-bin`, `qt-faststart`, `reviewctl-setup`,
`rex-open`, `scalar`, `stream`, `unzipsfx`, `wtype`, `zipcloak`, `zipgrep`,
`zipnote` and `zipsplit`. This fallback does not suggest program flags.
Run `devenv shell flake-test environment-completions` to check Tab in a PTY.

`Ctrl+R` (also `Alt+R`) searches the existing histdb database through a themed fzf
picker. Commands stay compact in the list; the lower preview shows the full
multiline command, host, directory, timestamp, exit status, and duration.
`Alt+H` filters the current host, `Alt+D` the exact current directory, and
`Alt+S` the selected command's session; press a filter again to disable it.
`Enter` inserts the command for editing, without executing it. `Esc`/`Ctrl+G`
return the typed query to the prompt. `Alt+J` changes to the selected command's
directory without running it. History remains local in `~/.histdb/zsh-history.db`
(or `$HISTDB_FILE`); no import, migration, account, or synchronization is needed.

```bash
devenv --profile claude shell flake-build environment
```

### Bitwarden CLI

The wrapped zsh provides `bw` and its upstream completion. On first use, [the wrapper](packages/_bitwarden.nix) creates a separate profile under `$XDG_CONFIG_HOME/bitwarden-tai-lung` (default `~/.config/bitwarden-tai-lung`). It does not modify the standard Bitwarden profile. An explicit `BITWARDENCLI_APPDATA_DIR` bypasses setup.

Check that `bw status` shows `https://vault.ssmirnovd.online` before entering credentials. Run `bw login` interactively. Use `bw unlock` for subsequent sessions. Keep session keys out of shell history, startup files and Nix. Run `bw lock` and `unset BW_SESSION` when done.

### Rex

The shell environment includes the pinned official `rex` server/CLI and the
unofficial `rex-tui` terminal client. From Ghostty's plain shell, explicitly run
`rex server start`, then `rex-tui create work`; later use `rex-tui attach work`.
Desktop startup is opt-in. [Tai Lung](packages/rex/README.md#connecting-to-tai-lung)
starts a personal Rex service for `server` at boot. It accepts connections via
existing SSH without opening a new port. Installing the packages does not rewrite
agent settings.
See [Rex setup and limitations](packages/rex/README.md) for personal-server usage,
the separate `nixosModules.rex` system-service module, persistence, and updates.

### Review with agents

`reviewctl-setup` installs the same `tuicr-review` skill for
[Codex](https://learn.chatgpt.com/docs/build-skills) in `~/.agents/skills` and
[Claude Code](https://code.claude.com/docs/en/skills) in `~/.claude/skills`
(`CLAUDE_CONFIG_DIR` is respected). It refuses to replace personal skills and is
never run on shell entry. Pi discovers the shared skill in `~/.agents/skills`
directly; the personal `~/pi-config` package does not keep a duplicate.

Ask Claude or Codex to use `tuicr-review` to review the diff and add its findings
to tuicr. Run the review in a terminal and save with `:wq`.

```bash
reviewctl open --repo "$PWD"
reviewctl open --repo "$PWD" --revset 'trunk()..@'
reviewctl list
reviewctl context REVIEW_ID
reviewctl comments REVIEW_ID
```

`context` exposes the saved diff path and exact tuicr session. An AI reviewer
uses `reviewctl add REVIEW_ID --author 'Codex AI Reviewer'` with tuicr comment
JSON on stdin; findings refresh in the open tuicr pane. The suffix
` AI Reviewer` distinguishes agent comments. Pi returns human comments to the composer.
`--revset` follows tuicr's combined review mode: the selected jj commits plus the
working change, from the oldest selected commit's parent through `@`.

In Pi, `/diff-review [JJ_REVSET]` opens tuicr in a split and pastes that review's
human comments into the composer on exit. `/ai-review REVIEW_ID [instructions]`
adds Pi findings without changing code.

Reviews live under `$XDG_STATE_HOME/tuicr-agent-review` (default
`~/.local/state/tuicr-agent-review`; override with `REVIEWCTL_HOME`). Each review
has its own tuicr data directory, shared with agents through `reviewctl`, while
using the normal tuicr config and editor. Native `tuicr review list` therefore
does not mix these reviews with unrelated sessions. Keep the chosen diff scope
unchanged inside tuicr; open another review to change revisions.

Pi records each delivered comment by content and recipient. Open a new review if the diff changes.

### Pi

Nix supplies the Pi runtime and CLI tools; mutable extensions, skills, prompts,
and instructions live in the standalone local package `~/pi-config`.
Pi's settings, models, credentials, memories and sessions remain in `~/.pi/agent`.
The runtime no longer overwrites settings or copies roles on launch.

Build it with `devenv shell flake-build pi`. The local package's
`python3 scripts/setup.py` connects its resources once, preserving existing
settings and saving backups. Resource edits take effect with `/reload` or a new
session. See [the runtime notes](packages/pi/README.md) and `~/pi-config/README.md`
for setup, tests and independent updates.

### GitHub Actions

The `check` workflow uses the same pinned devenv environment, with read-only GitHub permissions and no deployment or full NixOS/package-bundle builds:

- Every push, pull request, and manual run executes `devenv --profile ci test`: Alejandra, workflow/profile regression tests, [Sanctum registry fixtures](tests/_sanctum-registry.nix) with the pinned nixpkgs library, ShellCheck, and actionlint. This profile does not need private inputs or Claude authentication.
- Pushes and manual runs additionally evaluate the entire flake using `devenv --profile ci tasks run flake:eval`. Pull request events do not receive private sources or tokens; their coverage is intentionally narrower.
- `flake-eval` disables import-from-derivation (IFD) as well as check builds. Package expressions fetched from upstream must come from locked source inputs, not a derivation that needs building during evaluation. This keeps evaluation independent of a warm local build cache.
- Devenv is bootstrapped directly from the public nixpkgs revision in `devenv.lock`. CI checks out all private repositories over HTTPS at the revisions in `flake.lock`, with credential persistence disabled. For each source, `nix flake prefetch` adds the Git tree to the Nix store and CI verifies its NAR hash against the corresponding locked SSH input before evaluating the flake. Neither lock file is rewritten. `FLAKE_SKINEM_SOURCE` explicitly overrides the pin for local testing and also affects local deployments. Leave it unset for a locked build.

#### Enable private-source evaluation

The default `GITHUB_TOKEN` can read this repository, not a different private repository. Configure one fine-grained read-only token per private repository:

1. In your GitHub account, open **Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new token**.
2. Select resource owner **smirnov-daniil**, **Only select repositories** and the single repository for that token. Set **Contents: Read-only**. Set an expiration and rotate the token before it expires; no write permission is needed.
3. In the **flake repository**, open **Settings → Secrets and variables → Actions → New repository secret**. Use **`SKINEM_READ_TOKEN`** for `tributum`, **`BROWSEC_READ_TOKEN`** for `browsec-headless` and **`PECUNIA_READ_TOKEN`** for `pecunia`. Paste each token into its own secret. Do not put it in `devenv.yaml`, a Nix expression, `.env`, or a commit.
4. Publish the updated workflow and trigger a new push or **Actions → check → Run workflow**. Re-running an old workflow run still uses its old workflow revision.

If any secret is missing, push/manual runs fail with an explicit setup message after the credential-free checks. Expired tokens, missing repository access, or organization approval requirements also need to be resolved in GitHub. Do not use `pull_request_target` to expose credentials to untrusted changes.

References: [fine-grained tokens](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens), [Actions secrets](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets), [Claude Code integration](https://devenv.sh/integrations/claude-code/).

## Architecture

`flake.nix` imports `parts.nix` and `theme.nix` explicitly. `tools/_sources.nix` discovers modules recursively under `tests/`, `modules/`, `nixos/` and `packages/`. [Host discovery](hosts/_hosts.nix) handles `hosts/` separately. It skips `flake.nix`, `devenv.nix`, underscore-prefixed helpers, hidden paths, local overrides, generated state, `node_modules` and symlinks. Formatting still covers helpers and Nix sources outside the module roots.

- Every discovered `.nix` file must be a valid `flake-parts` module.
- `_*.nix` files are plain helpers and must be imported explicitly.
- `perSystem` defines outputs such as packages and checks for each system in `parts.nix`.
- `flake.modules.nixos.<name>` exports opt-in features for both automatic and standalone imports. `flake.nixosModules` exports host modules and explicitly imported components, including the Sanctum services.
- `flake.nixosConfigurations.<name>` exports NixOS hosts.
- `flake.openwrtConfigurations.<name>` exports the evaluated OpenWrt `config`, LAN `plan` and rendered UCI `profile`. The [OpenWrt evaluator](openwrt/default.nix) imports its option modules explicitly outside recursive flake-parts discovery. Host modules are exported under `flake.openwrtModules`.
- The `deploy-rs` and `sanctum` aggregates group related modules. `desktop` is a package, not a NixOS aggregate. Feature leaves should remain independently usable.

Repository layout:

- `hosts/<name>/default.nix`: host choices and facts. Keep encrypted files (`secrets.yaml` or `*.enc.yaml`) and SOPS/SecretSpec policy in `hosts/<name>/secrets/`. The layout check inspects names only. Discovery and formatting skip this directory.
- `profiles/*.nix`: shared data, imported explicitly by the component using it.
- `hosts/<name>/hardware.nix`: machine hardware. Keep Disko and local bindings beside it. Only a static hardware module with `_class = "openwrt"` selects the OpenWrt evaluator. Its LAN hostname must match the directory.
- `nixos/features/`: independently reusable NixOS features and compatibility aggregates.
- `packages/`: packages, wrappers, and package bundles. `packages/pi/` supplies the Pi runtime; personal Pi resources live in a separate local package.
- `tests/`: flake checks, package tests, workflow tests, fixtures and host invariants. The public output remains `checks.<system>`.

See [the catalog](docs/catalog.md) for exact output names and [nixos/README.md](nixos/README.md) for module configuration.

### Change rules

1. Give each setting one owner. Prefer the upstream NixOS option. Derive consumers from the evaluated value. For example, change the Sonarr port once and verify the listener, proxy and API client. A test may pin a deliberate host policy, but must also exercise an alternative value when testing propagation.
2. Use literal attribute sets, lists, strings, numbers, booleans and null in host and profile data. Keep hardware modules, secret bindings, paths, functions, priorities and integration logic outside the data. Put reusable behavior in a feature and package the executable separately. Check a leaf alone, enabled, and disabled in an aggregate. Check that disabling it removes its dependencies, proxy, timer and credentials where applicable. Reject unsupported combinations with an assertion naming the conflicting options.
3. Start with Nix options, upstream modules, generated configuration and systemd dependencies. Before introducing a runtime script, patch or inline command, explain which upstream interface is missing and how the extension can be removed. Keep policy in Nix. Put application behavior in a versioned package with a focused test. Moving a script into a Nix string does not change this requirement.
4. Assign one writer to each stateful resource. Keep setup for fresh installations separate from existing user data. Keep one-time migrations out of normal startup. For unavoidable writes, check compatibility before changing state, preserve unrelated values and verify a second run and a failed run. Document how to recover and which data must be backed up outside the host.
5. Require an explicit host decision for public access, increased privileges or automatic changes to user files. Keep secrets out of the store, process arguments and logs. Test with synthetic values and verify which services reload on rotation.
6. Reproduce the reported failure before fixing it. Add a check at the boundary that failed. For example, drive Kakoune through rex-tui and verify the selected buffer. A successful package build alone cannot verify interactive behavior.
7. Keep checks and fixtures in tests/. Remove obsolete inputs, commands, docs and tests along with a retired integration. Check the resulting environment for both removed and retained commands. Keep personal files outside the change.
8. Update the [user guide](docs/README.md) or relevant runbook when behavior changes. For new hosts, add a row to the host table. For changed outputs or registered services, [regenerate the catalog](docs/README.md#каталог). The credential-free workflow checks local documentation links and host coverage. Whole-flake evaluation checks the catalog.

In the change description, identify the setting owner and the behavior you verified. Include the recovery procedure for changes to persistent state. For temporary workarounds, record the upstream limitation and the condition for removal.

The [layout check](tests/_layout-check.nix) runs in `flake:workflow-test` without private inputs. It checks test placement under both platforms, packages, hosts and profiles. The [data check](tests/tools/test_data.py) parses profile and host data with tree-sitter-nix and Nix, without importing them. Run `devenv shell flake-test module-compatibility` to test external module overrides. The check skips hidden files and symlinks like module discovery. Review inline scripts and state changes manually.

### Package map

- [Browsec Desktop](packages/browsec.nix) packages the Electron GUI. Its optional [NixOS module](nixos/features/browsec.nix) installs the GUI and grants access to the network helper only when `programs.browsec.users` lists existing desktop accounts. Use `programs.browsec.package` to replace the application and its helper together. [Gru’s routing controls](nixos/README.md#browsec-on-gru) use the separate headless client.

- [Pecunia](packages/pecunia/default.nix) packages the CLI, receipt API and Telegram bot from the [Pecunia flake](https://github.com/smirnov-daniil/pecunia). Its nixpkgs input follows the root pin. Update it with `nix flake update pecunia`. Run `devenv shell flake-test pecunia` for the offline tests. See [server setup](nixos/README.md#pecunia) and [iPhone shortcuts](packages/pecunia/README.md).

- [RD05 build inputs](packages/rd05/_source.nix): `nix build .#rd05-source` prepares the Realtek port and four pinned feeds without full-flash templates. `nix build .#rd05-defconfig` checks the resulting OpenWrt configuration. `nix build .#rd05-downloads` fetches the 115 archives in the [download list](packages/rd05/requests.list). The source recipe fixes LuCI's fallback version and excludes the temporary build key from the device trust store. Package signature checks stay enabled. These commands do not produce or install firmware.
- [RD05 build environment](packages/rd05/_build-env.nix): `nix build .#rd05-build-env` unpacks 219 pinned Ubuntu Noble packages on x86_64 Linux without running package installation scripts. It tests GCC in a private mount and network namespace. The builder needs unprivileged user namespaces. Do not install this tree as a system root.
- [RD05 firmware](packages/rd05/_firmware.nix): `nix build .#rd05-prepare` checks the offline workspace, all download hashes and the exact configuration without compiling OpenWrt. On an x86_64 Linux builder with at least 60 GiB free, `nix build .#rd05-firmware --cores 12` builds the lab firmware. OpenWrt follows the Nix core count, capped at 12 jobs. The equivalent devenv tasks are `rd05:prepare` and `rd05:firmware`. Both run locally on the selected builder. Neither connects to the router or runs on shell entry. It exports only sysupgrade, initramfs, the package manifest and checksums. The lab build includes `ucert` but has no firmware trust key, so it rejects upgrades. To provision a release build, pass only the base64 public line of a dedicated usign key as `firmwarePublicKey` to `_source.nix` in `packages/rd05/default.nix`. The installed validator reads `/rom/etc/rd05/firmware.pub`, not the opkg keyring. Release signing must happen outside Nix. The temporary build signature is not a release signature. Neither image is a stock MiWiFi installer. The initramfs can write flash. Do not boot or flash either image on a live router.
- [RD05 release](packages/rd05/release.py): `devenv shell flake-build rd05-release` builds the offline tool. Run `devenv shell flake-test rd05-release` for the synthetic signing test. Run the resulting `.devenv/builds/rd05-release/bin/rd05-release` directly, outside Nix builds. Use `sign IMAGE --sha256 REVIEWED_SHA256 --public PUBLIC_FILE --secret PRIVATE_FILE --output NEW_IMAGE` only with a reviewed RD05 sysupgrade image provisioned with the matching firmware key. Keep the owner-only private file outside the checkout and Nix store. This replaces the temporary build signature in a new file, leaving the input unchanged. Use `verify NEW_IMAGE --public PUBLIC_FILE` with an independently trusted public key. Neither operation installs the image or establishes bootability.
- [RD05 configuration preview](packages/rd05/deploy-preview.py): `devenv shell rd05-deploy-preview` prints an offline JSON plan from the lab to the home example. It assumes the exact lab sections, including no existing APs. It does not inspect or modify a router. The 120-second rollback is a request to rpcd, not protection against loss of power or a daemon restart. Never confirm until you have reconnected and verified the new settings. Firmware verification is a separate `rd05-release verify` operation.
- [Slade build](packages/rd05/slade/_build.nix): `devenv shell flake-build slade-prepare` validates the inputs. `devenv shell slade-build` builds `slade-firmware` locally (x86_64 Linux, over 60 GiB free). It includes the public upgrade key and BusyBox `chpasswd` for installing an already hashed password. The output still needs separate signing via `rd05-release` before use. Neither command installs firmware or uses SOPS.
- [Slade deployment](packages/rd05/slade/deploy.py): run `devenv shell slade-deploy-test` for the offline transaction test. It uses synthetic credentials, real UCI and shadow tools, and simulated radio responses. On Gru, `devenv shell slade-deploy` contacts the router directly for a read-only preflight. It requires the independently verified SSH host key for `slade.lan` in Gru’s `known_hosts`, `~/.ssh/slade` on Gru and firmware with the matching public key. Do not use this on Et3rix. `devenv shell flake-deploy slade` (or `devenv shell -- slade-deploy --apply`) requests credentials and replaces the complete `dhcp`, `firewall` and `wireless` UCI files. Local changes in those files, including extra sections, will be lost. Finish pending UCI edits first. Use the checkout containing `hosts/slade/secrets/{secretspec.toml,router.enc.yaml}` on Gru. The project devenv shell supplies `agent-keys` with pinned SecretSpec and SOPS. The client calls this wrapper directly, without a separate user installation or a nested Nix shell. Decrypted values go to Slade over SSH, not to the device used to log in to Gru. The router stages a SHA-512 crypt hash and a shared 8–63 printable ASCII character passphrase, checks both radios, then waits for the client acknowledgement before replacing the password hash. The script reloads only changed services. The client also updates the two password authentication flags on the existing Dropbear section. Failure before confirmation triggers restoration of the previous files while the script is running. This does not test client association or protect against power loss, a killed process or a flash failure. It does not change the LAN gateway or flash firmware.
- [Slade](packages/rd05/slade/_profile.nix): `devenv shell flake-build rd05-slade` produces an OpenWrt overlay, not a flashable image. It sets the hostname on first boot, maps `slade.lan` to the gateway and installs only the dedicated public SSH key for Dropbear. A previously built image does not include these changes. The [SOPS policy](hosts/slade/secrets/.sops.yaml) selects only the Slade recipient for `router.enc.yaml`. Its identity stays in the standard `~/.config/sops/age/keys.txt` on Gru. On Gru, run `sops edit router.enc.yaml` from `hosts/slade/secrets`. Under the `slade` mapping set `wifi_psk` and `root_hash` (a SHA-512 crypt hash, not the password). The `slade` SecretSpec profile reads these nested fields. Edit with SOPS to preserve the two-level layout. Never copy the keyring into the checkout. Editing the encrypted file does not configure the device.
- [Home LAN](profiles/home-lan.nix): `devenv shell flake-build rd05-home-lan` renders `lan.json` and IPv4 UCI files under `.devenv/builds/rd05-home-lan/`. The gateway is `192.168.31.1`. DHCP reservations and `.lan` names map Tai Lung (Ethernet) to `.2`, Gru (Wi-Fi) to `.3` and Vilgax (Ethernet) to `.4`. `.5` stays unused. The dynamic pool runs from `.6` to `.254`. Only Tai Lung gets forced broadcast DHCP replies. Clients using Slade for DNS resolve Tai Lung’s public and LAN-accessible Sanctum services, the base domain and the SSH-over-TLS name directly to its LAN address. Slade uses exact names from the Tai Lung configuration and skips services that only allow Tailscale. Tai Lung restricts Homepage, Updaterr and Terminal to the configured LAN and Tailscale networks. Public DNS stays unchanged. Slade forwards IPv4 WAN TCP ports 80 and 443 to those same ports on Tai Lung. Slade silently drops unsolicited WAN input and forwarding by default, with an explicit exception for DHCP replies from the ISP. There is no separate port 22 redirect, but Tai Lung can still serve SSH on TCP 443 through nginx. The [home profile](packages/rd05/_home-profile.nix) combines these reservations with a single `WiFi` SSID on channels 36 and 6 (RU). Both radios start disabled until configured with credentials. The LAN export omits wireless settings, and `rd05-firmware` still builds the lab profile. The Tai Lung host derives its deployment subnet, music gateway rule and proxy exception from the same plan. This is an offline reference, not a migration or a replacement for live settings. Keep Wi-Fi keys outside Nix. The output contains device MAC addresses.
- [RD05 home example](packages/rd05/_home-example.nix): `devenv shell flake-build rd05-home-example` renders a synthetic DHCP WAN, LAN, firewall and two disabled WPA2 APs. It is not a site profile or a firmware overlay. The [profile](packages/rd05/_home.nix) requires explicit WAN protocol, country, SSIDs and channels. Only DHCP WAN is supported. Confirm local spectrum rules and provider settings before use. Do not put passphrases in Nix. The network test runs the lab and example separately.
- [RD05 network test](packages/rd05/_net-test.nix): `devenv tasks run rd05:net-test` requires x86_64 Linux with unprivileged user and network namespaces, veth, bridge and nftables. It tests the lab, example and home LAN UCI profiles with the pinned OpenWrt firewall4 templates, native dnsmasq and synthetic ubus interface data. The home case checks static DNS before leases, reserved addresses and broadcast delivery for Tai Lung. It tests DHCP on both links, DNS forwarding and rebinding protection, NAT, LAN access, WAN rejection in the lab and example, and silent WAN drops on Slade. It does not run netifd, emulate the switch or contact any physical device.
- [RD05 lab](packages/rd05/default.nix) builds an OpenWrt `files/` overlay, not a firmware image or a deployment target. Run `devenv shell flake-build rd05-lab` and `devenv shell flake-test rd05-lab`. The [lab profile](packages/rd05/_network.nix) uses `192.168.31.1/24` on `eth1`, DHCP on `eth2` and disabled radios. Use only on an isolated bench: the LAN address matches stock MiWiFi. The late UCI script restores lab settings after the RD05 port sets its own LAN address, without replacing device MACs. Do not copy the overlay to a running router.

- [packages/environment.nix](packages/environment.nix) exports a wrapped Zsh login shell and its completions. Use `packages.environment.override { shell = pkgs.bashInteractive; editor = packages.helix; }` to change the standalone defaults. Add CLI tools (including [Bitwarden CLI](#bitwarden-cli)) to the [shared list](packages/environment/_bundle.nix). The [NixOS module](nixos/features/environment.nix) selects the same shell for the configured user. See [shell selection](nixos/README.md#login-shell) and [Git and jj defaults](docs/README.md#git-и-jj).
- [Git](packages/git.nix) uses its build-time `ETC_GITCONFIG` path to read defaults before `/etc/gitconfig`. This keeps the path out of child processes, but changing those defaults rebuilds Git. [jj](packages/jujutsu.nix) needs a [small patch](packages/jj-system-defaults.patch) because jj 0.47.1 writes `config set --user` to the first user file, even if it is in the store. Replace the patch with a native system defaults path once jj supports one. Run `devenv shell flake-test vcs-config-precedence` when updating either program.
- [Niri](packages/niri/default.nix) exports `desktop` with the terminal and editor configured. [ghostty.nix](packages/ghostty.nix) provides `terminal`. [nix-check-bin.nix](packages/nix-check-bin.nix) opens a package's executables in the selected editor.
- Packages use `inputs.wrappers` for flags, environment and runtime dependencies. [parts.nix](parts.nix) declares `flake.wrappersModules`; [packages/niri](packages/niri/default.nix) exports the reusable Niri module for `inputs.wrapper-modules`. The [Niri](packages/niri/_session.nix) and [Umbriel](packages/umbriel/_session.nix) renderers accept explicit arguments without a NixOS configuration.
- [Ghostty](packages/ghostty.nix) runs directly on NixOS and through `nixglhost` on Ubuntu. Keep the NixOS bypass: scanning `/run/opengl-driver/lib` can force NVIDIA EGL on PRIME offload hosts.
- [Quickshell](packages/quickshell/default.nix) wraps both `quickshell` and `qs`. The wrapper passes the packaged QML directory with `-p`. `devenv shell flake-test quickshell-config` checks that the directory is a runtime dependency and that both commands use the same wrapper. After a QML update, start a new desktop session so the shell and IPC bindings use the same path. [shell.qml](packages/quickshell/shell.qml) owns IPC targets and needs `UseQApplication` for tray menus. `Common/Theme.qml` reads the resolved colors and monospace font from `QS_FLAKE_THEME_FILE` using Quickshell’s `FileView`. Start the wrapper rather than the bare QML directory: there is no second palette in QML.
- [Compositor.qml](packages/quickshell/Services/Compositor.qml) follows Niri events or Umbriel snapshots for windows, workspaces, keyboard layouts and focused screens. [Network.qml](packages/quickshell/Services/Network.qml) polls NetworkManager. The [lock screen](packages/quickshell/Modules/Lock/LockScreen.qml) uses the `login` PAM configuration. Suspend and hibernate from the menu wait for the compositor to confirm the lock. External sleep requests can outlast logind's inhibitor timeout.

### Desktop sessions

[Gru](hosts/gru/default.nix) starts Niri through greetd. Add `programs.umbriel.enable = true;` and `services.displayManager.defaultSession = "umbriel";` to keep both sessions and start Umbriel by default. To use only Umbriel, remove `programs.niri.enable` and the default selection. This also removes the Niri render device setting, kanshi and the mirror shortcut. Set `desktop.notifications.mako.enable = true;` for an external notification server.

In [Gru's declaration](hosts/gru/default.nix), replace the two primary selections to switch to Foot and Chromium. Keep the existing desktop, panel and session settings:

```nix
desktop.foot.primary = true;
desktop.chromium.primary = true;
```

Press F2 in tuigreet to pick another installed session. Set `desktop-session.loginManager = "ly";` on Gru to switch greeters. See [autostart and Niri options](nixos/README.md#desktop-session-startup).

Choose one primary terminal and at most one primary browser. Setting `primary = true` installs the program by default. Set `enable = false` on that program to keep its absolute command without adding it to the system profile. Set only `enable = true` to install a second program without selecting it. With no primary browser, the session omits `BROWSER` and web apps.

The Niri and Umbriel user services set `TERMINAL`, `FLAKE_TERMINAL_COMMAND`, the optional `BROWSER`, `XCURSOR_THEME`, `XCURSOR_SIZE` and, with the GTK integration, `GTK_THEME`. Programs started by the compositor inherit them. Text logins do not receive these defaults. Umbriel also publishes the two cursor variables to the user systemd manager and D-Bus activation environment. Services started during that session can inherit them. The launcher removes both from the user manager at logout; this does not change the environment of running processes.

The terminal shortcut starts the executable alone. Quickshell inserts the selected terminal's `execArgs` before the child command, for example `desktop.foot.execArgs = ["--title=Menu item" "-e"];`. See [desktop program modules](nixos/README.md#desktop-programs).

Keep the same [action names](packages/_desktop-keys.nix) when changing compositors. Set a shortcut to one key, a list of alternatives or `[]` to remove the binding without hiding the menu entry. The [menu and fallback](packages/_desktop-actions.nix) use the same commands as the shortcuts. Duplicate combinations, repeated modifiers and shortcuts for unavailable applications fail evaluation. The check resolves modifier and wheel aliases. Use one lowercase Russian or Latin letter or digit for each `webApps` entry's `ru` key. `features.display-mirror.shortcut` controls Niri's monitor shortcut. Gru disables the mirror when Niri is absent. The mirror script uses `pkgs.niri` for `niri msg` even if you override `programs.niri.package`. Check IPC compatibility when changing Niri versions.

Edit the [16 colors](profiles/theme.nix) as `#RRGGBB` and the [desktop resources](profiles/appearance.nix) separately. [Quickshell](packages/quickshell/_theme.nix) uses the same monospace family as the desktop. The [theme helper](lib/theme.nix) maps palette keys to roles, ANSI slots, hex and Kakoune RGB. The public `theme` and `themeNoHash` outputs contain only the original color keys. `devenv shell flake-test theme` checks an alternate color in the renderers and Quickshell, and checks Gru’s GTK, cursor and icon resources.

Set `desktop-session.icons.name` and `desktop-session.icons.package` together. The icon theme applies to GTK and Quickshell. `features.apps.packages` accepts individual package overrides or `null` to remove an application. Launch JACK applications with `pw-jack PROGRAM`.

Quickshell runs the notification server by default. To use mako in both compositors, set `desktop.notifications.mako.enable = true;`. The [adapter](packages/_quickshell-panel.nix) sets the wrapper’s `notifications` argument to `false`. The panel then skips the notification server, popups, history, history IPC and bell button. Battery alerts still go to the active server. It also removes the history entry from the shortcut menus and frees `Mod+N`. Assigning a shortcut to the unavailable history action fails validation. See [session startup and locking](nixos/README.md#desktop-session-startup).

The `gru-desktop` check validates both configs and alternate applications. `quickshell-session` runs the menu and lock in headless Sway. `quickshell-wifi-vm` tests Wi-Fi with two simulated radios. `umbriel-session-vm` drives the menu and window switcher on two virtual outputs. `desktop-login-vm` signs in through greetd, logs out, then chooses the other session with F2. It repeats the test in reverse order with each notification server. It checks the panel, D-Bus ownership, notification delivery, clipboard, locking and session cleanup. These VM checks require KVM.

## Add a feature

For [a Sanctum service](nixos/README.md#add-a-sanctum-service), use `_service.nix`. It registers the service for [the Sanctum aggregate](nixos/features/sanctum/default.nix) and both module checks. Skip the manual `enabledLeaves` fixture below.

For an opt-in feature, create `modules/banner.nix` as a flake-parts module:

```nix
{
  flake.modules.nixos.banner = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.features.banner;
  in {
    options.features.banner.enable = lib.mkEnableOption "banner";

    config = lib.mkIf cfg.enable {
      environment.systemPackages = [pkgs.figlet];
    };
  };
}
```

Then:

1. Import only the feature's actual prerequisites. Do not import a large aggregate merely to obtain one option.
2. Use an `enable` option when importing the module would otherwise change the system.
3. [Module checks](tests/nixos-modules.nix) discover exported leaves automatically. Register only aggregate modules under `aggregates`.
4. Add an `enabledLeaves` fixture when its enabled configuration should be evaluated too.
5. Add it to an aggregate only when every consumer of that aggregate should receive it.
6. Set `features.banner.enable = true;` on the selected host. `flake.modules.nixos` is already imported. For standalone use, import `inputs.myFlake.modules.nixos.banner`.

Run `devenv shell flake-test nixos-inventory` to check the Sanctum registry, aggregate exports and three module names per host. To evaluate the new module itself, run `devenv shell flake-test nixos-module-<name>` and, if applicable, `devenv shell flake-test nixos-enabled-<name>`.

## Add a package

Create `packages/<name>.nix`:

```nix
{...}: {
  perSystem = {pkgs, ...}: {
    packages.example = pkgs.example;
  };
}
```

For a custom derivation, assign it to `packages.example` in the same `perSystem` block. Package references depend on context:

```nix
self'.packages.example
```

Use `self'` inside `perSystem`, where it already represents the current system. In a NixOS module exported by a flake-parts module, capture `self` from the outer argument set and use:

```nix
self.packages.${pkgs.stdenv.hostPlatform.system}.example
```

A package output is not installed automatically. Add it deliberately to one of these consumers:

- a feature's `environment.systemPackages` for host-specific installation;
- the `tools` list in [packages/environment/_bundle.nix](packages/environment/_bundle.nix) for the standard CLI environment;
- another wrapper or aggregate package through `self'.packages`.

Use an underscore-prefixed helper for package data that is not itself a flake-parts module.

### bat integrations

`packages/bat/` builds bat's theme and immutable cache from the [palette](profiles/theme.nix). The standard CLI environment includes:

- `bat FILE`: themed file viewing; pipes remain uncolored by default.
- `man COMMAND` and `batman COMMAND`: highlighted manual pages.
- `batgrep PATTERN [PATH...]`: ripgrep matches with highlighted context.
- `batfd [FD_OPTIONS] [PATTERN] [PATH...]`: find files with fd and view them in one bat invocation, e.g. `batfd -e nix theme`.
- `battail [TAIL_OPTIONS] FILE...`: follow logs across rotation with log highlighting, e.g. `battail -n 100 app.log`.
- `batwatch FILE...`: redraw highlighted files when they change.

The `f` picker, Zsh's Ctrl-T and Kakoune's file/grep pickers use themed bat previews. History pickers have no file preview. Standard `cat`, `tail`, `fd`, `rg`, Git paging and the global `PAGER` are unchanged.

## Add a host

### OpenWrt

OpenWrt defaults to DHCP on WAN and a DROP policy for incoming WAN traffic. Port forwards remain explicit.

The [Slade export](hosts/_hosts.nix) composes [hardware](hosts/slade/hardware.nix) and [configuration](hosts/slade/configuration.nix) with `lib.evalModules`. Only the Realtek RD05 backend is supported. The shared [LAN data](profiles/home-lan.nix) sets addresses and DHCP policy. Set `networking.lan` to these input values, not independently chosen IP addresses. Existing complete plans are accepted only if they match the derived plan. The [plan](lib/lan-plan.nix) validates them and derives the same gateway and CIDR for Slade and Tai Lung. Change Wi-Fi, DNS, SSH password authentication and TCP forwards in [Slade data](hosts/slade/default.nix), and DHCP lease duration in the LAN data. The [Sanctum DNS integration](openwrt/features/_sanctum-dns.nix) looks up enabled services with an nginx virtual host and checks their access lists against the final LAN subnet. Set `features.sanctum.host` to a NixOS host on the LAN. `features.sanctum.dns` enables local records. Separately, `features.sanctum.forwardWeb` forwards both current nginx ports from the WAN. Changing a server port changes the next router configuration. Do not list these ports again in `features.firewall.forwards`. Omit both switches to render the router without evaluating the server. Run `devenv shell flake-test openwrt-slade` and `devenv tasks run rd05:net-test`. Applying settings requires the current administrator key and a second SSH connection for confirmation. Before applying any changes, Slade compares the staged `wireless` file, including the passphrase from SOPS, with the current file. If they differ and Gru is not connected through `eno2`, Slade rejects the entire deployment. SSH password authentication is disabled by the settings deployment, not by the signed image.

The RD05 module supplies the required packages. List only additions in `firmware.packages`. Adding a package requests a built-in OpenWrt package, not an opkg installation at deployment time. Review the dependency archives and update the pinned `firmware.configHash` for changed defconfigs. Missing required packages in ROM block deployment. This check is not a full comparison of kernel or package versions. New board settings, package contents or trust keys require a separate release. Use `nix eval --json .#openwrtConfigurations.slade.config.features` to inspect the public configuration. Do not put secret values in Nix.

### NixOS

Create `hosts/example/default.nix` with literal data:

```nix
{
  system.stateVersion = "25.11";
}
```

Add `hosts/example/hardware.nix`. For an evaluation-only container:

```nix
{
  boot.isContainer = true;
  nixpkgs.hostPlatform = "x86_64-linux";
}
```

The directory supplies the host name. Choose a name free in `nixosModules` and `checks` (see [the catalog](docs/catalog.md)). The devenv profiles `ci`, `full` and `claude` are reserved. Whole-flake evaluation rejects collisions. A direct module import can bypass that check, so run `devenv test` before using a new host name. The loader exports `nixosConfigurations.example`, `nixosModules.example`, `example-configuration` and `example-hardware`. Host evaluation checks are automatic for platforms listed in `systems` in [parts.nix](parts.nix). An optional `_node.nix` returns a single deploy target or `null`. Only the directory name determines its key in `deploy.nodes`. Add another platform to `systems` in `parts.nix` if it needs per-system outputs.

A file under `modules/` can contribute to `flake.modules.nixos.<feature>`. Every NixOS host imports these modules. Gate additional behavior with the appropriate option. Remove old activating wrappers, aliases and their compatibility-only tests once all consumers use the native options. Preserve actual host behavior and access policy.

Use [Aku](hosts/aku/default.nix) and the [host access rules](nixos/README.md#host-profiles) as examples. Use `configuration.nix` only for local bindings, as in Gru, Tai Lung and Slade. The loader imports literal options separately.

## Validate changes

Prefer `devenv test` during development. It includes new files without copying live devenv state into the flake source. For an environment without devenv, run the equivalent helpers with Nix, Alejandra, and jq available:

```bash
bash tools/flake-dev.sh format --check
bash tools/flake-dev.sh eval
bash tools/flake-dev.sh test --list
bash tools/flake-dev.sh test sanctum-invariants
bash tools/flake-dev.sh check
bash tools/flake-dev.sh host <host>
```

Run `statix check .` as an additional lint review; it may report advisory style findings that do not block evaluation.

Apply a local NixOS host with:

```bash
nh os switch
```

Deploy Tai Lung from Gru with:

```bash
devenv --profile tai-lung shell flake-deploy
```

When adding an output, verify its public name directly:

```bash
source_path=$(nix eval --impure --raw --expr '(import ./tools/_sources.nix).snapshot (toString ./.)')
nix eval --json "path:$source_path#modules.nixos" --apply builtins.attrNames
nix eval --json "path:$source_path#nixosModules" --apply builtins.attrNames
nix eval --json "path:$source_path#nixosConfigurations" --apply builtins.attrNames
nix eval --json "path:$source_path#packages.x86_64-linux" --apply builtins.attrNames
nix eval --json "path:$source_path#checks.x86_64-linux" --apply builtins.attrNames
```

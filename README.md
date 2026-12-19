# Modular Nix configuration

This flake builds reusable packages and NixOS modules for `aku`, `gru`, `lich`, and `tai-lung`. It uses `flake-parts` with recursive module discovery, so additions need little wiring but must follow the contracts below.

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
devenv --profile gru tasks run flake:host # build Gru, never switch it
```

`flake-test --list` prints one check name per line without building checks. `flake-test NAME` builds only `checks.<system>.NAME` and its dependencies, with the result at `.devenv/builds/check-NAME`. Use the bare name, for example `pi-runtime`, `tmux-workflow` or `nixos-enabled-sanctum-ttyd`. Some checks, including `tai-lung-toplevel` and `tai-lung-invariants`, require an entire system build. `flake-check` builds all checks.

Inside the shell, `flake-fmt [--check]`, `flake-eval`, `flake-test`, `flake-check`, `flake-build PACKAGE`, and `flake-host HOST` are available directly. Each `hosts/<name>/default.nix` creates a devenv profile that selects the default host for `flake-host`. An explicit argument overrides the profile. Profiles can be combined, for example `devenv --profile gru --profile full shell`. Build result links live in `.devenv/builds/`.

Checks and builds use a filtered source snapshot. It includes new/uncommitted sources and `.sops.yaml`, but excludes VCS metadata, `.devenv`, `.direnv`, local overrides, `.env` and `.env.*`, build result links, `.tasks` and `node_modules`. The filter also skips hidden files and directories except `.github`, `.gitignore`, SOPS policies under `secrets/`, and declared project resources. Under `.pi/`, `.agents/` and `.claude/`, only project resources listed in `tools/_sources.nix` are included (such as skills and handwritten Claude commands). Keep plaintext credentials outside the source tree; this filter is not a general secret scanner. `devenv.local.nix` and `devenv.local.yaml` are ignored personal overrides. No services or containers are needed for maintaining this repository, so use `devenv shell` and tasks, not `devenv up`.

Whole-flake evaluation and builds need SSH read access to `smirnov-daniil/tributum` (`skinem`) and `smirnov-daniil/browsec-headless`, or the locked Git trees already in the Nix store. Devenv does not provide credentials. Activation and deployment remain explicit operations described below.

After changing the root `nixpkgs` input in `flake.lock`, run `python3 tools/sync_nixpkgs.py` and commit `devenv.yaml` and `devenv.lock` with it. The script copies the locked revision and metadata offline, without updating other inputs. `devenv --profile ci test` checks agreement. `devenv update` alone does not update the NixOS flake. Official references: [profiles](https://devenv.sh/profiles/), [tasks](https://devenv.sh/tasks/), and [auto-activation](https://devenv.sh/auto-activation/).

The pinned devenv `v2.3.1` release still has `2.2.2` in its upstream `src/modules/latest-version` metadata. Its shell can therefore print a version-mismatch hint even with the correct lock file; this does not indicate a failed setup.

### Deployment

Use the declared deploy-rs node, currently `tai-lung`. A host profile selects a target; it does not create a deployment node or enable SSH access.

```bash
# Local preflight only: evaluate the target and activation derivation, no SSH/build.
devenv --profile tai-lung tasks run flake:deploy-check

# Explicit deployment from a terminal, with SSH access and the server sudo password.
devenv --profile tai-lung shell flake-deploy

# An explicit node argument overrides the selected host profile.
devenv shell flake-deploy tai-lung
```

`flake-deploy-check [NODE]` reports the configured hostname, SSH user, SSH options and activation derivation. It validates local evaluation, not connectivity, credentials, or the health of the remote server. `flake-deploy [NODE]` uses the same filtered working-tree snapshot and the `deploy-rs` package exported by this flake, pinned through `flake.lock`. It selects only `NODE.system`, preserves upstream pre-build checks and rollback behavior, and requests interactive confirmation before deployment. Unlike preflight, deployment builds checks and the system, copies its closure over SSH, and activates it; this can take substantial time and disk space.

Deployment limits local build parallelism to 75% of the available CPUs reported by `nproc`, rounded down with a minimum of one core. It runs one derivation at a time and passes the core budget to both the deploy-rs client build and its Nix subprocesses, including pre-build checks. For 32 available CPUs, this means `--max-jobs 1 --cores 24`. This is a builder parallelism limit (`NIX_BUILD_CORES`), not a hard CPU-time quota; builders must honor it. Other build commands and evaluation-only preflight are unchanged. To use new settings, restart a deployment during its build phase; completed store outputs are reused, but the interrupted derivation builds again. Do not interrupt activation or rollback blindly.

Deployment requires terminal stdin/stdout and is disabled when `CI` or `GITHUB_ACTIONS` is set. It is not a task, shell-entry hook, or dependency of any test. Use `devenv shell flake-deploy`, not a task runner, so interactive sudo retains the terminal. With the Claude profile active, preserve it: `devenv --profile claude --profile tai-lung shell flake-deploy` (only after explicit approval to deploy).

Tai Lung uses `server@ssmirnovd.online`, root activation, and interactive sudo. Keep SSH keys and credentials outside the repository; devenv does not provision them or decrypt SOPS secrets locally. See [nixos/README.md](nixos/README.md) for access prerequisites. For custom deploy-rs options, the same pinned client is available through `nix run .#deploy-rs -- --help`; use this lower-level interface deliberately, as it does not have the wrapper's terminal/CI safeguards or source filtering.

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

### Luna Decisions MCP for Codex

`luna-decisions-mcp` exposes `luna_decide` over stdio using the pinned Python MCP
SDK. It sends text, image/JSON message content, or conversation evidence to
OpenAI's `POST /v1/decisions` with `gpt-6-luna`. Questions support `predicate`,
`choice`, and `score`; answers retain the API's probabilities, confidence,
refusals, and usage. The tool makes a billed API request. It does not execute
the actions it selects or automatically route subagents.

Build and register it explicitly; nothing connects on shell entry:

```bash
devenv shell flake-build luna-decisions-mcp
luna_package=$(readlink -f .devenv/builds/luna-decisions-mcp)
# A separate profile keeps the standalone MCP alive across Nix garbage collection.
nix profile add --profile ~/.local/state/nix/profiles/luna-decisions "$luna_package"
~/.local/state/nix/profiles/luna-decisions/bin/luna-decisions-setup \
  ~/.local/state/nix/profiles/luna-decisions/bin/luna-decisions-mcp
```

The standard `packages.environment` also includes both commands. When using that
environment, run `luna-decisions-setup "$(command -v luna-decisions-mcp)"` instead.
Setup merges one `mcp_servers.luna-decisions` entry into `$CODEX_HOME/config.toml`
(default `~/.codex/config.toml`), keeps other settings, and saves a private dated
backup before changes. It refuses to overwrite a managed config symlink or an
unrelated server with the same name. Restart Codex or reload MCP servers after
registration. Rebuild and rerun setup when changing the packaged server; replace
the standalone profile's package when using that installation method.

Supply credentials outside the repository and the Nix store:

- Export `OPENAI_API_KEY` in the environment that launches Codex; setup forwards
  the variable by name without storing its value.
- Alternatively, put the key in `~/.config/luna-decisions/api-key` with mode
  `0600`. `XDG_CONFIG_HOME` changes the config root, and
  `LUNA_DECISIONS_API_KEY_FILE` selects a different file. The key is reread for
  each call, so file rotation does not require a server restart.
- `OPENAI_ORG_ID` and `OPENAI_PROJECT_ID` are optional and forwarded by name.

Existing ChatGPT authentication in Codex is not an OpenAI API key. Discovery
works without credentials, but a decision call reports the missing key. API
errors omit response bodies and secrets; timeouts are not retried automatically
because the first request may already have been processed.

Example arguments for `luna_decide`:

```json
{
  "input": "Find the function that parses the configuration file.",
  "questions": [{
    "type": "choice",
    "name": "worker_profile",
    "instructions": "Choose the smallest suitable worker profile.",
    "choices": [
      {"value": "quick", "description": "Finding definitions and extracting facts."},
      {"value": "standard", "description": "Implementing a bounded code change."},
      {"value": "deep", "description": "Investigating complex behavior or architecture."}
    ]
  }]
}
```

The package check exercises MCP discovery and calls, request validation, mocked
API responses and errors, and config preservation without external credentials.
See the [Decisions guide](https://developers.openai.com/api/docs/guides/decisions).

Claude Code can also use this stdio server. Integrating the Codex agent itself
requires a client for [`codex app-server`](https://learn.chatgpt.com/docs/app-server):
it exposes its own JSON-RPC protocol, rather than MCP. A Claude MCP adapter can
translate tool calls into `thread/start` and `turn/start`, pass model/effort,
and relay results and approval requests. The locally installed Codex 0.172.0
supports app-server and no longer lists the old `mcp-server` command.

### Terminal workspace

Ghostty opens the normal login shell without a tmux chooser or automatic attach.
`packages.environment` no longer adds tmux or the `mux`, `mux-repo`, and
`mux-exec` helpers. Their configuration and package outputs remain in
`packages/tmux/` for optional use. Ghostty's existing keybindings are unchanged;
its built-in tab/split shortcuts remain disabled.

The retained tmux workflow below is opt-in, not the default terminal startup.
Projects use separate sessions (spaces), windows are tabs, and splits are panes.
`mux PATH` creates or attaches a project session with a single shell tab. New
sessions start an interactive shell whose native hook activates the nearest
trusted `devenv.nix`.
Without a devenv project, a local `flake.nix` uses `nix develop`; otherwise the
shell stays outside a development environment.
It does not open an editor, create worktrees, change revisions, or launch agents.
Existing sessions and their tabs are left unchanged.
An `.ff/repo.yml` umbrella remains one space even when `mux` runs inside a
submodule. Session names include a short path hash to distinguish same-named
projects. Kakoune is also the default `$EDITOR`.

The wrapped zsh aliases `c` to `clear`. Trust a project once with `devenv allow`;
its environment also applies to nested repositories. The native hook does not
re-enter an already active devenv shell. Project packages' zsh completions are
refreshed after PATH changes. Direct editor commands (`Ctrl+Space e`) and
review/Jujutsu popups use `mux-exec` to enter the nearest trusted devenv project
while preserving the selected directory and command arguments. Without a devenv
project, commands run normally; an untrusted project is never bypassed. After
rebuilding, install the updated environment in the profile used by your login
shell, then start a fresh shell and tmux server. Native activation prefers the
installed login-shell executable: launching a staged `bin/zsh` alone can still
spawn an old subshell. Existing editor processes retain their original environment.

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

To use the retained tmux workflow explicitly, build its launcher separately:

```bash
devenv shell flake-build tmux-project
./.devenv/builds/tmux-project/bin/mux ~/fft/baloo
```

All tmux keyboard shortcuts start with `Ctrl+Space`, then release it and press the next key:

| Key | Action |
| --- | --- |
| `a` / `A` | Agent picker / toggle the ccmux sidebar |
| `w` / `W` | Space picker / tab and pane tree |
| `c` / `e` | New shell tab / Kakoune tab |
| `v` / `-` | Split right / below |
| `h j k l` / `H J K L` | Focus / resize a pane |
| `z` / `d` | Zoom pane / detach, keeping processes alive |
| `1…9` / `p` / `n` | Select / previous / next tab |
| `(` / `)` | Previous / next space |
| `r` / `g` | tuicr review / jjui popup |
| `R` / `G` | tuicr review / jjui in a new tab |
| `!` | Move the running review/jjui popup into a tab; otherwise break the pane into a tab |
| `Space` | sysq shell assistant |

`sysq` uses the shared Codex app-server daemon and Codex authentication. Install
and log in to `codex` separately; the CLI must support `app-server daemon start`
and `app-server proxy` (tested with 0.174.0). Sysq starts the daemon when needed
and disconnects only its proxy on exit, leaving the shared daemon running.
The first interactive request opens a model picker and saves the choice in
`~/.cache/sysq/model` (or under `XDG_CACHE_HOME`). Use `sysq models` to list
Codex model IDs and `sysq model` or `sysq model MODEL` to save a choice.
`sysq --model MODEL QUESTION` overrides `SYSQ_MODEL`, which overrides the saved
choice. Old `openai-codex/MODEL` selections are accepted; other Pi provider IDs
must be replaced with a Codex model. Non-interactive requests without a model
fail with the available choices instead of silently selecting one. Zsh model
completion uses the last fetched catalog, so Tab never starts or waits for Codex.

Every request continues the saved Codex thread, including explicit one-shot
requests. The private pointer is stored in
`${XDG_STATE_HOME:-$HOME/.local/state}/sysq/session.json`; it has no expiry.
Codex stores the conversation itself. `sysq context` shows the thread ID and
`sysq new` resets the pointer without deleting the old Codex conversation.
Old Pi transcript/cache files are not imported. Responses are never cached;
`--refresh` remains accepted but does not reset the conversation. Concurrent
requests sharing a session fail rather than interleave turns. If another terminal
resets the session while a prompt is open, its next follow-up fails instead of
silently switching threads; reopen sysq or explicitly use `/new`.

At sysq's interactive prompt and in the `?`/`Alt+?` shell widgets, answers are
followed by `Follow-up (Enter to close):`, or a command selector with
`Ask a follow-up` and `Close`. Follow-ups stay in the same conversation.
The widgets insert selected commands into the shell buffer without executing
them. The Zsh integration also wraps ordinary `sysq`: after selecting a command,
it fills the next shell prompt without pressing Enter, including for multiline
commands. Explicit `sysq QUESTION` stays one-shot; piped requests only print the
answer and suggestions. Selections are also copied through Wayland, X11, or a
tmux buffer when available. Without Zsh integration, the executable copies and
prints the selection but cannot modify its parent shell's input line.

The packaged Zsh loads the integration automatically. To try the rebuilt sysq
in an existing Zsh without activating the system, run from this repository:

```zsh
eval "$(.devenv/builds/sysq/bin/sysq init zsh)"
```

This binds the integration to that exact executable, even when an older sysq is
still on `PATH`.

Sysq requests a read-only, network-disabled command sandbox, never grants
approval requests, and disables configured MCP servers, plugins, hooks,
subagents, and project instructions for its threads. This is not a general
isolation guarantee for the user's shared daemon or a tool-name allowlist:
Codex can perform local read-only inspection. `--web` enables Codex's built-in
web search, not arbitrary command network access. Keep the same `--web` setting
throughout a conversation; run `sysq new` before changing it because a loaded
Codex thread retains its initial configuration. No Pi web extensions are needed.
`sysq doctor` reports Codex, the selected model, the session, and the catalog.
`SYSQ_CODEX_SOCKET` can select an already-running app-server Unix socket instead
of auto-starting the default daemon; use `sysq new` when changing the socket or
`CODEX_HOME`.

Numbered space and agent navigation also requires `Ctrl+Space` first:

| Key after prefix | Action |
| --- | --- |
| `Alt+Shift+1…9` | Select a space in creation order (US symbols `!…(`) |
| `Ctrl+Alt+[` / `Ctrl+Alt+]` | Previous / next agent in this space |
| `Ctrl+Alt+1…9` | Select an agent pane in creation order |

Without the prefix, Alt combinations and `Ctrl+b` pass through to Kakoune and
other applications. Ghostty does not bind `Alt+t`. Press `Ctrl+Space` twice to
send a literal `Ctrl+Space` to the application. Reloading the tmux configuration
also removes the former direct bindings from an existing server; no restart is
needed. The Ctrl+Alt combinations require the terminal's extended-key support
(enabled for Ghostty).
The Nix tmux configuration sets `extended-keys-format csi-u` for Pi. If an older
running server still uses `xterm`, apply it without closing sessions:
`tmux set -s extended-keys-format csi-u`. New servers use the packaged setting.
The agent picker captures its launching client with `run-shell -C` and passes
`--client-tty` to ccmux. Passing `#{client_tty}` directly through `display-popup -e`
leaves a literal format string on tmux 3.7c and prevents switching to an agent.
The tmux wrapper also provides `tmux` and `sleep` on the server's PATH for
background jobs. Pane flashing is disabled in both the ccmux picker and sidebar.
ccmux's UI and ANSI preview palette, as well as tmux popup backgrounds and
borders, use `theme.nix`. Existing ccmux preferences are preserved; the packaged
defaults are available through the `packages.<system>.ccmux.defaultConfig`
attribute when updating an existing theme.

The packaged tmux 3.8 clips popups correctly with a top status line without
local patches. A PTY regression test checks popup borders after synchronized
frames while both the background pane and popup update. An older 3.7c server
can avoid the bug with `tmux set -g status-position bottom`; the new version
takes effect when a new server starts. Detaching and reattaching alone does
not replace the server; keep running sessions alive until their work is done.

Review and jjui open a repository picker for `.ff/repo.yml` projects, using each
node's real `path`, including nested modules and excluding unloaded modules.
For ordinary repositories they open directly in the nearest repository.
`mux-repo tuicr [PATH]` and `mux-repo jjui [PATH]` expose the same picker in a shell.
The tuicr shortcut starts plain `tuicr`, so its native revision selector lets you
choose what to review. It does not force a revision range or launch `reviewctl`'s
agent-handoff picker afterward. Inside either popup, `Ctrl+Space !` moves the
running application into a tab in the launching space without restarting it.
Closing the popup without promoting it stops its application and removes its
temporary session. Failed commands keep their diagnostic visible until Enter.

[ccmux](https://github.com/epilande/ccmux) and [tuicr](https://github.com/agavra/tuicr)
track their upstream `main` branches through source inputs, with exact revisions
recorded in `flake.lock` and package versions read from upstream manifests. Update
both without changing other inputs:

```bash
nix flake update ccmux tuicr
```

New ccmux dependencies can require refreshing the Bun fixed-output hash in
`packages/ccmux/default.nix`; upstream changes can also require rebasing local patches.
ccmux is built from source with locked Bun dependencies and a local tuicr adapter.
Its daemon starts when a tmux
client attaches or the agent picker opens. Initial preferences enable Linux
desktop notifications for waiting/finished agents and group agents by tmux
session, so Baloo's modules stay together. Existing `~/.config/ccmux/ccmux.json`
is preserved; `CCMUX_HOME` selects another writable state directory.

Enter on a background Claude agent switches to its existing frontend or named
attach tab; it never creates a new tab. The fleet frontend is recognized by
its unique Claude pane title and project, since its PID differs from the
background worker's. If it cannot be identified, choose **Attach agent** in
the context menu to explicitly open a `ccmux-agent-<id>` tab running
`claude attach <id>`. Existing tabs are reused. New connections open in the
existing project space (including an umbrella's submodules), falling back to
the picker's space if there is no unique match. Only the terminal that opened
the picker is switched.

Run this once from the packaged environment to connect agent lifecycle hooks:

```bash
ccmux-setup
reviewctl-setup
ccmux setup --agent claude --agent codex --status
```

`ccmux-setup` merges upstream hooks with existing settings, saves dated backups,
and gives the hook scripts Nix-provided Bash and utilities. It refuses to overwrite
managed settings symlinks. It is an explicit command, never a shell-entry hook.
Restart agent sessions to load newly installed
hooks; if Codex requests hook trust, review them in `/hooks`. Without hooks,
ccmux can still discover agent panes, with less precise session matching.
`ccmux notify` tests notification delivery. To adjust an existing configuration:
`ccmux config set notifications.enabled true` and `ccmux config set groupBy session`.

### Rex

The shell environment includes the pinned official `rex` server/CLI and the
unofficial `rex-tui` terminal client. From Ghostty's plain shell, explicitly run
`rex server start`, then `rex-tui create work`; later use `rex-tui attach work`.
The existing ccmux/review integrations remain tmux-specific; they are not adapted
to Rex.
Desktop startup is opt-in. [Tai Lung](packages/rex/README.md#connecting-to-tai-lung)
starts a personal Rex service for `server` at boot. It accepts connections via
existing SSH without opening a new port. Installing the packages does not rewrite
agent settings.
See [Rex setup and limitations](packages/rex/README.md) for personal-server usage,
the separate `nixosModules.rex` system-service module, persistence, and updates.

### Review with agents

In the ccmux picker, `d` reviews the selected agent's
working change and `D` reviews its branch (`trunk()..@` for jj; merge base for
Git). Umbrella projects first offer the submodule picker. Save and leave tuicr
with `:wq`; ccmux then offers the human comments back to the selected agent.
`reviewHandback` retains ccmux's `confirm` default, with `fill` and `auto` available
as explicit preferences. The sidebar itself does not launch review; use `Ctrl+Space a`.

`reviewctl-setup` installs the same `tuicr-review` skill for
[Codex](https://learn.chatgpt.com/docs/build-skills) in `~/.agents/skills` and
[Claude Code](https://code.claude.com/docs/en/skills) in `~/.claude/skills`
(`CLAUDE_CONFIG_DIR` is respected). It refuses to replace personal skills and is
never run on shell entry. Pi discovers the shared skill in `~/.agents/skills`
directly; the personal `~/pi-config` package does not keep a duplicate.

Ask Claude or Codex to use `tuicr-review` to review the diff and add its findings
to tuicr. The agent can open a review beside its own tmux pane:

```bash
reviewctl open --repo "$PWD" --pane
reviewctl open --repo "$PWD" --pane --revset 'trunk()..@'
reviewctl list
reviewctl context REVIEW_ID
reviewctl comments REVIEW_ID
reviewctl handoff REVIEW_ID [ANOTHER_REVIEW_ID ...]
```

`context` exposes the saved diff path and exact tuicr session. An AI reviewer
uses `reviewctl add REVIEW_ID --author 'Codex AI Reviewer'` with tuicr comment
JSON on stdin; findings refresh in the open tuicr pane. The suffix
` AI Reviewer` distinguishes agent comments. Automatic return to the author
includes only human comments; `handoff` lets you select AI findings too. Multiple
Baloo submodule reviews can be sent together to one agent in the umbrella space.
`--revset` follows tuicr's combined review mode: the selected jj commits plus the
working change, from the oldest selected commit's parent through `@`.

In Pi, `/diff-review [JJ_REVSET]` opens tuicr in a split and pastes that review's
human comments into the composer on exit. `/ai-review REVIEW_ID [instructions]`
adds Pi findings without changing code. It no longer requires Herdr.

Reviews live under `$XDG_STATE_HOME/tuicr-agent-review` (default
`~/.local/state/tuicr-agent-review`; override with `REVIEWCTL_HOME`). Each review
has its own tuicr data directory, shared with agents through `reviewctl`, while
using the normal tuicr config and editor. Native `tuicr review list` therefore
does not mix these reviews with unrelated sessions. Keep the chosen diff scope
unchanged inside tuicr; open another review to change revisions.

Handback checks the diff snapshot, exact recipient, project, and idle status.
It records delivery per comment content and recipient, including composer fills;
delivery does not mean the finding is resolved. A changed diff requires a new
review. Comments remain available if handback fails or is cancelled. No agent
is started and no jj workspace is created by opening a review.

### Pi

Nix supplies the Pi runtime and CLI tools; mutable extensions, skills, prompts,
agent roles and instructions live in the standalone local package `~/pi-config`.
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
- Pushes and manual runs additionally evaluate the entire flake using `devenv --profile ci tasks run flake:eval`. Pull request events do not receive either private source or token; their coverage is intentionally narrower.
- `flake-eval` disables import-from-derivation (IFD) as well as check builds. Package expressions fetched from upstream must come from locked source inputs (as with `herdr`), not a derivation that needs building during evaluation. This keeps evaluation independent of a warm local build cache.
- Devenv is bootstrapped directly from the public nixpkgs revision in `devenv.lock`. CI checks out both private repositories over HTTPS at the revisions in `flake.lock`, with credential persistence disabled. For both sources, `nix flake prefetch` adds the Git tree to the Nix store and CI verifies its NAR hash against the corresponding locked SSH input before evaluating the flake. Neither lock file is rewritten. `FLAKE_SKINEM_SOURCE` explicitly overrides the pin for local testing and also affects local deployments. Leave it unset for a locked build.

#### Enable private-source evaluation

The default `GITHUB_TOKEN` can read this repository, not a different private repository. Configure one fine-grained read-only token per private repository:

1. In your GitHub account, open **Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new token**.
2. Select resource owner **smirnov-daniil**, **Only select repositories** and the single repository for that token. Set **Contents: Read-only**. Set an expiration and rotate the token before it expires; no write permission is needed.
3. In the **flake repository**, open **Settings → Secrets and variables → Actions → New repository secret**. Use **`SKINEM_READ_TOKEN`** for `tributum` and **`BROWSEC_READ_TOKEN`** for `browsec-headless`. Paste each token into its own secret. Do not put it in `devenv.yaml`, a Nix expression, `.env`, or a commit.
4. Publish the updated workflow and trigger a new push or **Actions → check → Run workflow**. Re-running an old workflow run still uses its old workflow revision.

If either secret is missing, push/manual runs fail with an explicit setup message after the credential-free checks. Expired tokens, missing repository access, or organization approval requirements also need to be resolved in GitHub. Do not use `pull_request_target` to expose credentials to untrusted changes.

References: [fine-grained tokens](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens), [Actions secrets](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets), [Claude Code integration](https://devenv.sh/integrations/claude-code/).

## Architecture

`flake.nix` imports `parts.nix` and `theme.nix` explicitly. `tools/_sources.nix` discovers modules recursively only under `tests/`, `hosts/`, `nixos/` and `packages/`. It skips `flake.nix`, `devenv.nix`, underscore-prefixed helpers, hidden paths, local overrides, generated state, `node_modules` and symlinks. Formatting still covers helpers and Nix sources outside the module roots.

- Every discovered `.nix` file must be a valid `flake-parts` module.
- `_*.nix` files are plain helpers and must be imported explicitly.
- `perSystem` defines outputs such as packages and checks for each system in `parts.nix`.
- `flake.nixosModules.<name>` exports reusable NixOS modules.
- `flake.nixosConfigurations.<name>` exports complete hosts.
- Aggregate modules such as `base`, `general`, `desktop`, `deploy-rs`, and `sanctum` preserve convenient defaults. Feature leaves should remain independently usable.

Repository layout:

- `hosts/<name>/`: host composition, configuration, hardware, and encrypted secrets.
- `nixos/base/`: shared options and minimal foundations.
- `nixos/features/`: independently reusable NixOS features and compatibility aggregates.
- `packages/`: packages, wrappers, and package bundles. `packages/pi/` supplies the Pi runtime and SkillOpt CLI; personal Pi resources live in a separate local package.
- `tests/`: flake checks, package tests, workflow tests, fixtures and host invariants. The public output remains `checks.<system>`.

See [nixos/README.md](nixos/README.md) for the current module catalog and Tai Lung deployment instructions.

### Package map

- [packages/environment.nix](packages/environment.nix) bundles CLI tools in the wrapped zsh login shell, builds the niri desktop and exposes Ghostty as `terminal`. [user-environment.nix](nixos/features/user-environment.nix) selects the shell and sets Git/jj author names. Email comes from the user's VCS configuration.
- Packages use `inputs.wrappers` for flags, environment and runtime dependencies. [parts.nix](parts.nix) declares `flake.wrappersModules`; [packages/niri.nix](packages/niri.nix) exports a reusable niri module for `inputs.wrapper-modules`. [desktop-session.nix](nixos/features/desktop-session.nix) passes host `preferences.autostart` entries to it.
- [Ghostty](packages/ghostty.nix) runs directly on NixOS and through `nixglhost` on Ubuntu. Keep the NixOS bypass: scanning `/run/opengl-driver/lib` can force NVIDIA EGL on PRIME offload hosts.
- [Quickshell](packages/quickshell/default.nix) wraps both `quickshell` and `qs`. The wrapper passes the packaged QML directory with `-p`. `devenv shell flake-test quickshell-config` checks that the directory is a runtime dependency and that both commands use the same wrapper. After a QML update, start a new desktop session so the shell and IPC bindings use the same path. [shell.qml](packages/quickshell/shell.qml) owns IPC targets and needs `UseQApplication` for tray menus. `Common/Theme.qml` reads the [palette](theme.nix) via `QS_FLAKE_THEME_FILE` and `QML_XHR_ALLOW_FILE_READ`.
- [Compositor.qml](packages/quickshell/Services/Compositor.qml) follows Niri events or Umbriel snapshots for windows, workspaces, keyboard layouts and focused screens. [Network.qml](packages/quickshell/Services/Network.qml) polls NetworkManager. The [lock screen](packages/quickshell/Modules/Lock/LockScreen.qml) uses the `login` PAM configuration. Suspend and hibernate from the menu wait for the compositor to confirm the lock. External sleep requests can outlast logind's inhibitor timeout.

### Desktop sessions

Choose the sessions in one place. The first is the default. Gru ships with Niri and greetd. In a host using the `desktop` module, this example offers Umbriel too.

```nix
desktop-session = {
  compositors = ["niri" "umbriel"];
  loginManager = "greetd";
  terminalPackage = pkgs.foot;
  browserPackage = pkgs.chromium;
  keyboard.modifier = "Super";
  shortcuts.menu = "Mod+I";
};
```

Set `loginManager = "ly"` to switch greeters. Keep the same [action names](packages/_desktop-keys.nix) when changing compositors. A key, a list of keys, or `[]` binds, aliases, or disables an action. A conflicting combination fails evaluation. `features.display-mirror.shortcut` controls Niri's monitor shortcut. Gru disables the mirror when Niri is absent. `browserPackage = null` removes the browser and its web apps from the menu. `programs.zen-browser.package` is an alias for the same option. `terminalExecArgs` defaults to `["-e"]` for terminal applications.

The `gru-desktop` check validates both configs and alternate applications. `quickshell-session` runs the menu and lock in headless Sway. `quickshell-wifi-vm` tests Wi-Fi with two simulated radios. `umbriel-session-vm` drives the menu and window switcher on two virtual outputs. Both VM checks require KVM.

## Add a feature

For [a Sanctum service](nixos/README.md#add-a-sanctum-service), use `_service.nix` and add the name to `serviceNames` in [the Sanctum aggregate](nixos/features/sanctum/default.nix). That list also generates both module checks. Skip the manual `enabledLeaves` fixture below.

For other features, create `nixos/features/<name>.nix` as a flake-parts module:

```nix
{self, ...}: {
  flake.nixosModules.example = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.features.example;
  in {
    options.features.example.enable = lib.mkEnableOption "example";

    config = lib.mkIf cfg.enable {
      environment.systemPackages = [pkgs.example];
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
6. Import it from the selected host's `<host>-configuration` module and enable its options there.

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
- `packages.environment` in `packages/environment.nix` for the standard CLI environment;
- another wrapper or aggregate package through `self'.packages`.

Use an underscore-prefixed helper for package data that is not itself a flake-parts module.

### bat integrations

`packages/bat/` builds bat's theme and immutable cache from `theme.nix`. The standard CLI environment includes:

- `bat FILE`: themed file viewing; pipes remain uncolored by default.
- `man COMMAND` and `batman COMMAND`: highlighted manual pages.
- `batgrep PATTERN [PATH...]`: ripgrep matches with highlighted context.
- `batfd [FD_OPTIONS] [PATTERN] [PATH...]`: find files with fd and view them in one bat invocation, e.g. `batfd -e nix theme`.
- `battail [TAIL_OPTIONS] FILE...`: follow logs across rotation with log highlighting, e.g. `battail -n 100 app.log`.
- `batwatch FILE...`: redraw highlighted files when they change.

The `f` picker, Zsh's Ctrl-T and Kakoune's file/grep pickers use themed bat previews. History pickers have no file preview. Standard `cat`, `tail`, `fd`, `rg`, Git paging and the global `PAGER` are unchanged.

## Add a host

Create:

```text
hosts/<name>/
├── default.nix
├── configuration.nix
├── hardware.nix
└── secrets/             optional, encrypted only
```

`configuration.nix` exports a named constituent:

```nix
{self, ...}: {
  flake.nixosModules.example-configuration = {config, pkgs, ...}: {
    imports = [
      self.nixosModules.base
      self.nixosModules.general
    ];

    preferences.hostname = "example";
    system.stateVersion = "25.11";
  };
}
```

Wrap generated hardware configuration as another flake-parts module:

```nix
{
  flake.nixosModules.example-hardware = {config, lib, modulesPath, ...}: {
    imports = [(modulesPath + "/installer/scan/not-detected.nix")];
  };
}
```

Do not copy raw `nixos-generate-config` output over `hardware.nix` without preserving this wrapper.

Compose the host explicitly in `default.nix`:

```nix
{
  inputs,
  self,
  ...
}: let
  inherit (import ../_lib.nix {inherit inputs;}) mkHost;
  modules = [
    self.nixosModules.example-configuration
    self.nixosModules.example-hardware
  ];
in {
  flake = {
    nixosModules.example.imports = modules;
    nixosConfigurations.example = mkHost {
      modules = [self.nixosModules.example];
    };
  };
}
```

The aggregate `nixosModules.example` is retained as a reusable compatibility output. The directory name, devenv profile and `nixosConfigurations` output must match. Every exported host automatically gets an evaluation check. Add host-specific assertions separately when persistence, secrets, deployment, or package-footprint invariants need protection.

`mkHost` defaults to `x86_64-linux`. Pass `system` explicitly for another architecture and add that architecture to `systems` in `parts.nix` if per-system outputs are required.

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
nix eval --json "path:$source_path#nixosModules" --apply builtins.attrNames
nix eval --json "path:$source_path#nixosConfigurations" --apply builtins.attrNames
nix eval --json "path:$source_path#packages.x86_64-linux" --apply builtins.attrNames
nix eval --json "path:$source_path#checks.x86_64-linux" --apply builtins.attrNames
```

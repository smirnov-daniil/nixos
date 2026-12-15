# Claude Code

@AGENTS.md

Follow the shared change and safety rules above. See [README.md](README.md#claude-code) for setup.

- Keep `--profile claude` in every nested devenv invocation, including `devenv --profile claude test` and `devenv --profile claude --profile ci test`. Omitting it can remove the generated symlinks mid-session.
- Edit `tools/_claude.nix` for `.claude/settings.json`, `/flake-check` and `/flake-format`. Preserve `.claude/settings.local.json`, handwritten commands and user settings.
- `/flake-check` runs the default tests and evaluates the flake without building checks. `/flake-format` rewrites Nix files, verifies formatting and reviews the jj diff.
- Never grant blanket Bash or devenv permissions, bypass prompts or run expensive builds from edit hooks. Permission prompts are not a sandbox.

# Repository guidance

This file defines the agent workflow. For human instructions start at [docs/README.md](docs/README.md). Use [README.md](README.md) for the extension contracts, [nixos/README.md](nixos/README.md) for service policy and [docs/catalog.md](docs/catalog.md) for evaluated output names. Do not treat examples or a passing preflight as authorization.

## Before editing

- Use Jujutsu (`jj`) for history mutations. Inspect `jj status`, `jj log -r '@ | @-'` and `jj diff`. Create or reuse a described change for one purpose, preserve unrelated work and use conventional commit messages.
- Deployment requires explicit, one-time user approval in the current chat.
- Before requesting approval, present the target host, exact revision
  and a summary of pending changes.
- Approval is valid only for the specified host and revision.
- Any change to the deployment target or revision invalidates approval.
- Never infer approval from previous deployments or general instructions.
- Build, test and review requests do not authorize deployment.
- Preserve authentication, host key verification and rollback safeguards.
- Do not read plaintext credentials, `.env*`, SSH private keys or SOPS age identities. Do not bypass permission prompts or enable automatic approval without explicit permission in chat.

## Architecture

- `flake.nix` imports `parts.nix` and `theme.nix` explicitly. `tools/sources.nix` discovers modules under `tests/`, `modules/`, `nixos/` and `packages/`. See [discovery exclusions](README.md#architecture).
- Every discovered `.nix` file must be a valid `flake-parts` module.
- A regular `default.nix` ends discovery for that subtree. Import helpers explicitly and give them plain names. Reserve `_*.nix` for helpers in directories still scanned for modules.
- Follow the [change rules](README.md#change-rules) when editing or reviewing this repository.
- Keep host choices in literal `hosts/<name>/default.nix`, hardware and local bindings beside it and encrypted files under `secrets/`. Do not register hosts manually. [Host discovery](hosts/default.nix) exports both module pairs and NixOS aggregates. Static hardware with `_class = "openwrt"` uses the separate evaluator.
- Define opt-in features in `flake.modules.nixos`. Every NixOS host imports them, so gate effects. Use the same leaf for standalone imports. Retire activating wrappers, aliases and their compatibility-only tests once consumers migrate.
- Shared NixOS modules live in `modules/` and `nixos/features/`. Leaves should remain independently usable; aggregates are compatibility and convenience boundaries.
- Packages and wrappers live under `packages/` and are exported from `perSystem`.
- [Pi runtime](packages/pi/README.md) is installed through `packages.environment`. Personal resources live in `~/pi-config`, mutable state in `~/.pi/agent`. Do not restore startup-time settings or role rewriting in the Nix wrapper.
- For wrapper, desktop and Quickshell entry points see [the package map](README.md#package-map).

## Change workflow

- Keep [Tai Lung deployment instructions](hosts/tai-lung/README.md) current in the same change as any user-facing changes to deployment commands, routes, users or keys. Keep access policy details in [nixos/README.md](nixos/README.md#tai-lung-deployment-access).

- Feature: export a named `flake.modules.nixos` leaf, add standalone and enabled checks as appropriate, then enable it on the selected host.
- Package: export it under `perSystem.packages`, then add it explicitly to a feature, wrapper, or package bundle when installation is intended.
- Host: follow the [host pattern](README.md#nixos) for data and hardware. NixOS evaluation checks are generated automatically.
- [Sanctum service](nixos/README.md#add-a-sanctum-service): use `_service.nix` to export the leaf and contribute its name to the aggregate and module checks. Keep host enablement separate.
- Keep encrypted secrets under each host's `secrets/` directory and never add plaintext credentials.

## Documentation ownership

Update documentation in the same change as behavior. Keep the procedure in one place and link to it from other guides. Do not copy session logs, private paths to credentials, or machine-specific command output into the guides.

| Change | Update | Verify |
| --- | --- | --- |
| Host roles, common commands or prerequisites | [User guide](docs/README.md), [development guide](README.md) | Compare with `hosts/`, `devenv.nix` and `tools/flake-dev.sh`. |
| Export names or enabled Sanctum entries | [Catalog](docs/catalog.md) | [Regenerate](docs/README.md#каталог), inspect the diff and run `devenv test`. Never hand-edit the catalog. |
| Desktop, service, network or storage behavior | [NixOS guide](nixos/README.md) or the relevant host guide | Check both defaults and host overrides. Distinguish declared settings from live state. |
| Package operation and personal setup | [Package map](README.md#package-map) or the package README | Check the actual wrapper entry point and the relevant package check. |
| Agent workflow or tool permissions | This file, [Claude setup](README.md#claude-code) or the matching skill | Preserve approval boundaries. Check generated settings at their source. |

## Validation

Use the pinned devenv environment. Report what actually ran and any missing private inputs. Never substitute a stub for whole-flake validation.

- `devenv --profile ci test`: formatting, workflow tests, documentation links, ShellCheck and actionlint without private inputs. Shell command tests mock Nix; source fixtures run real Nix evaluations.
- `devenv test`: formatting, workflow tests and whole-flake evaluation without check builds. Requires the locked private inputs.
- `devenv shell flake-test --list`: list checks for this system. `devenv shell flake-test NAME` builds one check and its dependencies. Check the cost first: `tai-lung-toplevel` and `tai-lung-invariants` build the host.
- `devenv shell flake-build PACKAGE`: build one package. Run `devenv --profile full test` (all check builds) or a host build only when needed or requested.
- `devenv tasks run flake:format`: rewrites Nix files. Inspect the diff first and preserve unrelated edits.

Use `statix check .` for advisory lint review. Use `nh os switch` for a local host and `devenv --profile tai-lung shell flake-deploy` from Gru for Tai Lung, only with explicit user authorization to activate/deploy. `devenv --profile tai-lung tasks run flake:deploy-check` only evaluates the local deployment target; it does not build, connect over SSH, or activate. Never attach deployment to tests or shell entry.

After changing the root `nixpkgs` pin in `flake.lock`, run `python3 tools/sync_nixpkgs.py` to update `devenv.yaml` and `devenv.lock`. Do not add automatic deployment, secret decryption, or Git hooks to shell entry. See README.md for bootstrap and standalone helper commands.

The `ci` profile runs credential-free workflow checks and isolated Sanctum registry fixtures; whole-flake evaluation is a separate push/manual CI step using the locked private sources and `SKINEM_READ_TOKEN`, `BROWSEC_READ_TOKEN` and `PECUNIA_READ_TOKEN`. Never expose any private token or source to pull request events.

With the [Claude profile](README.md#claude-code) active, keep `--profile claude` in every nested devenv command, including `devenv --profile claude --profile ci test`. Otherwise devenv can remove the generated symlinks mid-session. Edit [tools/claude.nix](tools/claude.nix), not generated files. Preserve personal settings and handwritten commands. Never grant blanket Bash or devenv permissions or run expensive builds from edit hooks.

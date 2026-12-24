# Repository guidance

Use [README.md](README.md) as the authoritative guide for adding features, packages, and hosts. Use [nixos/README.md](nixos/README.md) for the module catalog and deploy-rs workflow.

## Before editing

- Use Jujutsu (`jj`) for history mutations. Inspect `jj status`, `jj log -r '@ | @-'` and `jj diff`. Create or reuse a described change for one purpose, preserve unrelated work and use conventional commit messages.
- Never activate a system, deploy, execute commands remotely, restart services, publish or decrypt secrets without explicit approval for that action and target. Build and test requests grant none of these permissions.
- Do not read plaintext credentials, `.env*`, SSH private keys or SOPS age identities. Do not bypass permission prompts or enable automatic approval.

## Architecture

- `flake.nix` imports `parts.nix` and `theme.nix` explicitly. `tools/_sources.nix` discovers modules only in `tests/`, `hosts/`, `nixos/` and `packages/`. See [discovery exclusions](README.md#architecture).
- Every discovered `.nix` file must be a valid `flake-parts` module.
- `_*.nix` files are plain helpers and require explicit imports.
- Host profiles follow `hosts/<name>/default.nix`. Follow the [change rules](README.md#change-rules) when editing or reviewing this repository.
- A host exports separate `<host>-configuration` and `<host>-hardware` modules, composes them in `hosts/<host>/default.nix`, and retains `nixosModules.<host>` as an aggregate.
- Shared NixOS modules live in `nixos/base/` and `nixos/features/`. Leaves should remain independently usable; aggregates are compatibility and convenience boundaries.
- Packages and wrappers live under `packages/` and are exported from `perSystem`.
- [Pi runtime](packages/pi/README.md) is installed through `packages.environment`. Personal resources live in `~/pi-config`, mutable state in `~/.pi/agent`. Do not restore startup-time settings or role rewriting in the Nix wrapper.
- For wrapper, desktop and Quickshell entry points see [the package map](README.md#package-map). `NOTES.md` and `user/NOTES.md` are historical records, not instructions.

## Change workflow

- Keep [Tai Lung deployment instructions](hosts/tai-lung/README.md) current in the same change as any user-facing changes to deployment commands, routes, users or keys. Keep access policy details in [nixos/README.md](nixos/README.md#tai-lung-deployment-access).

- Feature: export a named `flake.nixosModules` leaf, add standalone and enabled checks as appropriate, then import it from the selected host.
- Package: export it under `perSystem.packages`, then add it explicitly to a feature, wrapper, or package bundle when installation is intended.
- Host: use the three-file host pattern and `hosts/_lib.nix`; host evaluation checks are generated automatically.
- [Sanctum service](nixos/README.md#add-a-sanctum-service): use `_service.nix` and register the name once in `serviceNames` in `nixos/features/sanctum/default.nix`. This drives the aggregate and both module checks. Keep host enablement separate.
- Keep encrypted secrets under each host's `secrets/` directory and never add plaintext credentials.

## Validation

Use the pinned devenv environment. Report what actually ran and any missing private inputs. Never substitute a stub for whole-flake validation.

- `devenv --profile ci test`: formatting, workflow tests, ShellCheck and actionlint without private inputs. Shell command tests mock Nix; source fixtures run real Nix evaluations.
- `devenv test`: formatting, workflow tests and whole-flake evaluation without check builds. Requires the locked private inputs.
- `devenv shell flake-test --list`: list checks for this system. `devenv shell flake-test NAME` builds one check and its dependencies. Check the cost first: `tai-lung-toplevel` and `tai-lung-invariants` build the host.
- `devenv shell flake-build PACKAGE`: build one package. Run `devenv --profile full test` (all check builds) or a host build only when needed or requested.
- `devenv tasks run flake:format`: rewrites Nix files. Inspect the diff first and preserve unrelated edits.

Use `statix check .` for advisory lint review. Use `nh os switch` for a local host and `devenv --profile tai-lung shell flake-deploy` from Gru for Tai Lung, only with explicit user authorization to activate/deploy. `devenv --profile tai-lung tasks run flake:deploy-check` only evaluates the local deployment target; it does not build, connect over SSH, or activate. Never attach deployment to tests or shell entry.

After changing the root `nixpkgs` pin in `flake.lock`, run `python3 tools/sync_nixpkgs.py` to update `devenv.yaml` and `devenv.lock`. Do not add automatic deployment, secret decryption, or Git hooks to shell entry. See README.md for bootstrap and standalone helper commands.

The `ci` profile runs credential-free workflow checks and isolated Sanctum registry fixtures; whole-flake evaluation is a separate push/manual CI step using the locked private sources and `SKINEM_READ_TOKEN` and `BROWSEC_READ_TOKEN`. Never expose either token or source to pull request events. The opt-in `claude` profile generates ignored settings and commands from `tools/_claude.nix`; preserve the profile in nested devenv invocations and never overwrite personal Claude settings.

---
name: extend-dendritic-nix-flake
description: Add NixOS features, packages, and automatically discovered hosts safely in this repository's recursive flake-parts architecture.
---

# Extend the dendritic Nix flake

1. Follow the recursive module discovery rules in `README.md`: ordinary discovered `.nix` files must be flake-parts modules; `_*.nix` helpers require explicit imports. Hidden/generated/local state and symlinks are excluded.
2. Use `flake.modules.nixos` for automatically imported opt-in features. Use the same export standalone. Remove old activating wrappers, aliases and compatibility-only tests after migrating their consumers. Keep leaves independently usable. Standalone checks discover exported leaves automatically. Add an enabled fixture when useful. For Sanctum, follow `nixos/README.md#add-a-sanctum-service` instead: `_service.nix` exports the leaf, and `serviceNames` in `nixos/features/sanctum/default.nix` supplies both the aggregate and the two module checks.
3. Export packages under `perSystem.packages`. Use `self'.packages` within `perSystem`; capture outer `self` and select `self.packages.${pkgs.stdenv.hostPlatform.system}` inside exported NixOS modules.
4. Add only `hosts/<name>/default.nix` (literal options) and `hardware.nix` for a new host. Keep local bindings and encrypted `secrets/` beside them. `hosts/_hosts.nix` derives exports automatically. Mark static OpenWrt hardware with `_class = "openwrt"` and match the LAN hostname. Run the layout, data and module compatibility checks.
5. Generate host checks by filtering `self.nixosConfigurations` to the current `perSystem` platform. Keep host-specific package invariants platform-gated.
6. Use the pinned devenv workflow: `devenv test`, with relevant profile checks when needed. It includes new/uncommitted files and excludes mutable runtime state. Preserve an active `claude` profile. Build affected outputs only when needed for validation; do not activate or deploy without explicit authorization.
7. Update the relevant human guide in the same change. Add new hosts to the table in `docs/README.md`. Follow its catalog instructions to regenerate `docs/catalog.md` after changing exports or enabled Sanctum entries. Keep agent workflow changes in `AGENTS.md` and Claude-only details in `CLAUDE.md`.

---
name: fix-niri-greetd-prime-session
description: Diagnose Niri/greetd boot and hybrid-GPU GL failures on NixOS without conflating display-manager, compositor, shell, and client failures.
---

Treat plain TTY, failed Niri, missing QuickShell, and client EGL failures as separate layers. Do not change GPU selection or greetd TTY handling without target-host logs.

1. From the failed boot, capture `systemctl status greetd.service display-manager.service graphical.target --no-pager -l`, `systemctl get-default`, `systemctl is-enabled greetd.service`, `systemctl cat greetd.service`, and `journalctl -b -u greetd.service --no-pager -n 200`. If greetd is absent, investigate the selected boot generation; if failed, use its stable status and journal error; if active but invisible, then inspect VT ownership.
2. Preserve relevant logs before a reboot. Identify the previous boot generation for recovery. Do not reboot, switch generations or roll back without explicit approval for that host and revision under `AGENTS.md`.
3. Missing QuickShell is downstream of Niri not running; inspect it only after the compositor starts.
4. Capture target GPU topology with `lspci -Dnnk -d ::03xx` and `/dev/dri/by-path` before pinning any render node. On Gru compare both outputs of `hosts/gru/_intel.nix` with the actual PCI device and render node.
5. Once `niri-session` is running, check `systemctl --user status niri.service` and relevant lines of `journalctl --user -b -u niri.service` without dumping the session environment. Check the exact Ghostty wrapper path/version, and run Ghostty via `systemd-run --user --wait --pipe --collect` to preserve its EGL error. Compare default and offloaded `eglinfo -B`/renderer diagnostics.
6. A cleanup wrapper used only by greetd does not cover manual or desktop-entry `niri-session` launches. If environment cleanup is proven necessary, place it in the common session entrypoint and fail visibly if cleanup cannot be applied.
7. Validate statically with `devenv test` (evaluation without check builds), generated service/config inspection, and `niri validate`, but state clearly that these cannot establish target-host VT or EGL behavior.

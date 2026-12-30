# Pi runtime

Nix supplies the Pi executable and command-line tools. Personal Pi resources
are maintained separately in the native local package at `~/pi-config`.
Its README documents setup, resource tests, updates and rollback.

- `default.nix` exports `pi-unwrapped` and `pi`.
- `packages.environment` includes Pi. The smoke check lives in `tests/packages/pi/`.
- The `pi` flake input pins the runtime; changing personal configuration needs
  no flake edit or Nix rebuild.

The wrapper adds `rg`, `fd`, `eza`, `jj`, Git, GitHub CLI, Node/npm, clang tools
and review tools to Pi's PATH. It has no startup hooks, resource arguments,
model defaults, role copying or settings merging. It respects Pi's native
`PI_CODING_AGENT_DIR` handling.

Check a candidate before updating an installed profile. To test a new upstream release, first update the `pi` input with `nix flake update pi` and review the lock-file diff. From the repository root:

```sh
devenv shell flake-test pi-runtime
devenv shell flake-build pi
./.devenv/builds/pi/bin/pi --version
```

Building alone does not update the installed environment. Run the personal
configuration's compatibility checks against the candidate before upgrading.
If you installed `environment` with `nix profile`, confirm the entry and source with
`nix profile list`, then use `nix profile upgrade environment` for that entry.
For a NixOS login shell, update the host through the normal system workflow.
Start a new login shell and check `command -v pi` and `pi --version`.
Existing shells and Pi processes retain their old environment.

Pi reads mutable settings, models, authentication, sessions and memory from
`~/.pi/agent`. The local package's one-time `scripts/setup.py` registers its path
and links `APPEND_SYSTEM.md` and `sol-pi.json`. Use `pi config` to change resource
selection. Restart Pi after changing packages. Delegation uses Clique through
the shared skill and the external `cq` command.

`tuicr`, its shared agent-review skill and repository-specific `.pi/` state
remain independent. Pi discovers the shared tuicr skill in `~/.agents/skills`
directly; the personal package does not keep a duplicate. Update the shared
installation explicitly when changing `packages/review/tuicr-review`.

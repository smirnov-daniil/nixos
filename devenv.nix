{
  pkgs,
  lib,
  config,
  ...
}: let
  command = action: ''exec bash "$DEVENV_ROOT/tools/flake-dev.sh" ${action} "$@"'';
  agentKeys = pkgs.writeShellApplication {
    name = "agent-keys";
    runtimeInputs = with pkgs; [coreutils gawk secretspec sops];
    text = builtins.readFile ./tools/agent-keys.sh;
  };
  testPython = pkgs.python3.withPackages (ps: [ps.tree-sitter ps.tree-sitter-grammars.tree-sitter-nix]);
  task = exec: {
    inherit exec;
    cwd = config.devenv.root;
    showOutput = true;
  };
in {
  languages.nix.enable = true;
  packages = with pkgs; [alejandra coreutils jq jujutsu ripgrep python3 shellcheck actionlint agentKeys] ++ lib.optionals pkgs.stdenv.isLinux [iproute2];
  env.SLADE_AGENT_KEYS = lib.getExe agentKeys;
  dotenv.enable = false;
  dotenv.disableHint = true;

  scripts = {
    flake-fmt.exec = command "format";
    flake-eval.exec = command "eval";
    flake-check.exec = command "check";
    flake-test.exec = command "test";
    flake-build.exec = command "build";
    rd05-prepare.exec = command "build rd05-prepare";
    rd05-deploy-preview.exec = ''
      set -eu
      flake-build rd05-deploy-preview "$@"
      exec jq . "$DEVENV_ROOT/.devenv/builds/rd05-deploy-preview"
    '';
    rd05-net-test.exec = ''
      set -eu
      flake-build rd05-net-test "$@"
      exec "$DEVENV_ROOT/.devenv/builds/rd05-net-test/bin/rd05-net-test"
    '';
    rd05-firmware.exec = command "build rd05-firmware";
    slade-build.exec = command "build slade-firmware";
    slade-deploy.exec = ''
      set -eu
      flake-build rd05-slade
      flake-build rd05-home-lan
      exec python3 -I "$DEVENV_ROOT/packages/rd05/slade/deploy.py" settings "$@"
    '';
    slade-deploy-test.exec = ''
      set -eu
      flake-build slade-deploy-test
      exec "$DEVENV_ROOT/.devenv/builds/slade-deploy-test/bin/slade-deploy-test"
    '';
    flake-host.exec = command "host";
    flake-deploy-check.exec = command "deploy-check";
    flake-deploy.exec = command "deploy";
    flake-upgrade.exec = command "upgrade";
    flake-deploy-route.exec = command "deploy-route";
  };

  profiles = let
    names = (import ./tools/_sources.nix).hostNames ./.;
    hosts = lib.genAttrs names (host: {module.env.FLAKE_HOST = host;});
    other = {
      claude.module = import ./tools/_claude.nix;
      ci.module = {lib, ...}: {
        languages.nix.lsp.enable = false;
        tasks."flake:test".after = lib.mkForce ["flake:format-check" "flake:workflow-test"];
      };
      # Explicit opt-in: default tests only evaluate, never build whole systems.
      full.module = {config, ...}: {
        tasks."flake:check".before = lib.optional config.devenv.isTesting "devenv:enterTest";
      };
    };
    reserved = lib.intersectLists names (builtins.attrNames other);
  in
    assert lib.assertMsg (reserved == []) "Host names collide with devenv profiles: ${lib.concatStringsSep ", " reserved}";
      hosts // other;

  tasks = {
    "flake:format" = task "flake-fmt";
    "flake:format-check" = task "flake-fmt --check";
    "flake:workflow-test" = task ''
      ${testPython}/bin/python3 -B -m unittest discover -s tests/tools -p 'test_*.py' -v
      nix eval --offline --impure --expr 'assert import ./tests/_sanctum-registry.nix (import ${pkgs.path}/lib); true'
      nix eval --offline --impure --expr 'import ./tests/_layout-check.nix ./.'
      shellcheck tools/flake-dev.sh
      actionlint
    '';
    "flake:eval" = task "flake-eval";
    "flake:check" = task "flake-check";
    "flake:host" = task "flake-host";
    "rd05:prepare" = task "rd05-prepare";
    "rd05:net-test" = task "rd05-net-test";
    "rd05:firmware" = task "rd05-firmware";
    # Deployment with interactive sudo needs a terminal.
    # Only the local, build-free preflight is exposed as a task.
    "flake:deploy-check" = task "flake-deploy-check";
    "flake:test" =
      (task "true")
      // {
        after = ["flake:format-check" "flake:workflow-test" "flake:eval"];
        before = lib.optional config.devenv.isTesting "devenv:enterTest";
      };
  };

  enterShell = ''
    echo 'flake: flake-fmt | flake-eval | flake-build PACKAGE | flake-host HOST' >&2
    echo 'Tests: devenv test | flake-test --list | flake-test CHECK | devenv --profile full test' >&2
    echo 'Deploy: flake-deploy-check NODE (local); flake-deploy NODE (applies immediately); flake-upgrade slade IMAGE [--apply]' >&2
  '';
}

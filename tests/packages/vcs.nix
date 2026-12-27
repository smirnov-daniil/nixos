{
  self,
  inputs,
  ...
}: {
  perSystem = {
    pkgs,
    system,
    lib,
    self',
    ...
  }: let
    inherit (self') packages;
    customName = ''Alice "A" Example'';
    custom =
      (inputs.nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          self.modules.nixos.environment
          {
            boot.isContainer = true;
            system.stateVersion = "25.11";
            features.environment.enable = true;
            preferences.user.fullname = customName;
          }
        ];
      }).config;
    identity = ["GIT_AUTHOR_NAME" "GIT_COMMITTER_NAME" "GIT_AUTHOR_EMAIL" "GIT_COMMITTER_EMAIL" "JJ_USER" "JJ_EMAIL"];
    unset = cfg: lib.all (key: !(builtins.hasAttr key cfg.environment.variables)) identity;
  in {
    checks.vcs-config-precedence = assert unset custom;
    assert lib.all (host: host.config.environment ? bundleShell -> unset host.config) (lib.attrValues self.nixosConfigurations);
    assert packages.jjui.configuration.extraPackages == [packages.jujutsu];
      pkgs.runCommand "vcs-config-precedence" {
        nativeBuildInputs = [pkgs.python3 pkgs.git pkgs.less];
        inherit customName;
        defaultName = (import ../../profiles/author.nix).fullname;
        git = lib.getExe packages.git;
        jj = lib.getExe packages.jujutsu;
        jjui = lib.getExe packages.jjui;
        uiProbe = pkgs.writeShellScript "jjui-editor-probe" ''
          set -eu
          test "$JJUI" = 1
          test "$1" = "$JJUI_CONFIG_DIR/config.toml"
          test -r "$1"
          jj config get snapshot.max-new-file-size
          jj config get user.name
        '';
        nativeGit = lib.getExe pkgs.git;
        nativeJj = lib.getExe pkgs.jujutsu;
        bundle = "${packages.environment}${packages.environment.shellPath}";
        customBundle = "${custom.environment.shellPackage}${custom.environment.shellPackage.shellPath}";
      } ''
        python3 -I ${./vcs.py} -v
        touch "$out"
      '';
  };
}

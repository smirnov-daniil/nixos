{
  inputs,
  self,
  ...
}: {
  perSystem = {
    lib,
    pkgs,
    system,
    ...
  }: let
    node = self.nixosConfigurations.tai-lung;
    taiLung = node.config;
    rex = taiLung.features.rex-session.package;
    browsec = taiLung.services.browsec-headless;
    browsecProfile = inputs.browsec-headless.packages.${system}.desktop-profile;
    valid = config: import ./_tai-lung.nix {inherit config inputs lib pkgs system;};
    deployPackage = inputs.deploy-rs.packages.${system}.default;
    invariants = assert valid taiLung;
    assert !lib.elem deployPackage taiLung.environment.systemPackages;
      pkgs.runCommand "tai-lung-invariants" {
        systemPath = taiLung.system.build.toplevel;
        systemClosure = pkgs.closureInfo {rootPaths = [taiLung.system.build.toplevel];};
      } ''
        ${lib.optionalString taiLung.sanctum.media.browsec.enable ''
          test "$systemPath/sw/bin/browsec" -ef "${browsec.package}/bin/browsec"
          test -e "$systemPath/etc/systemd/system/multi-user.target.wants/browsec-mode-split.service"
          test -e "$systemPath/etc/systemd/system/multi-user.target.wants/browsec-headless.service"
          grep -Fxq '${browsecProfile}' "$systemClosure/store-paths"
          grep -Fq '${browsec.profile}' "$systemPath/etc/systemd/system/browsec-headless.service"
        ''}
        test ! -e "$systemPath/etc/systemd/system/xray.service"
        test ! -e "$systemPath/sw/bin/ghostty"
        test -e "$systemPath/sw/share/terminfo/x/xterm-ghostty"
        ${lib.optionalString taiLung.features.rex-session.enable ''
          test "$systemPath/sw/bin/rex" -ef "${rex}/bin/rex"
          test -e "$systemPath/etc/systemd/user/default.target.wants/rex.service"
        ''}
        touch "$out"
      '';
  in {
    checks = lib.optionalAttrs (node.pkgs.stdenv.hostPlatform.system == system) {
      tai-lung-toplevel = taiLung.system.build.toplevel;
      tai-lung-invariants = invariants;
      tai-lung-settings = import ./_tai-lung-settings.nix {inherit inputs self lib pkgs valid;};
    };
  };
}

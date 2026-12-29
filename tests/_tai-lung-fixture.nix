{
  self,
  lib,
}: let
  data = import ../hosts/tai-lung;
  fixture =
    data
    // {
      access = data.access // {deployFrom = ["lan" "mesh"];};
      systemd = removeAttrs (data.systemd or {}) ["services"];
      features = {
        inherit (data.features) user-account rex-session;
        mesh.trustInterface = true;
      };
      services = {
        inherit (data.services) logind blueman openssh scrutiny minecraft-servers browsec-headless recyclarr btrfs;
        tailscale = {
          enable = true;
          openFirewall = true;
          extraSetFlags = ["--ssh=false" "--accept-dns=false"];
        };
      };
      sanctum =
        data.sanctum
        // {
          pecunia = data.sanctum.pecunia // {api.enable = true;};
          media = removeAttrs data.sanctum.media ["browsec" "bypass"];
        };
    };
in
  self.nixosConfigurations.tai-lung.extendModules {
    modules = [
      {
        disabledModules = [../hosts/tai-lung/default.nix];
        config = fixture;
      }
    ];
  }

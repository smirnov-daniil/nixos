{nixosConfigurations}: {
  imports = [(import ../../openwrt/features/sanctum-dns.nix {inherit nixosConfigurations;})];
  networking.lan = import ../../profiles/home-lan.nix;
  features.ssh.authorizedKey = ../../packages/rd05/slade/admin.pub;
  firmware.publicKey = ../../packages/rd05/slade/firmware.pub;
}

{self, ...}: {
  perSystem = {pkgs, ...}: {
    checks.sanctum-git-vm = pkgs.testers.runNixOSTest {
      name = "sanctum-git";
      qemu.forceAccel = true;
      nodes.machine = {pkgs, ...}: {
        imports = [self.nixosModules.sanctum-git];
        networking.useDHCP = false;
        environment.systemPackages = [pkgs.git];
        services.openssh.enable = true;
        sanctum.git = {
          enable = true;
          repositories = ["fixture"];
        };
        environment.etc."git-test-transport" = {
          mode = "0755";
          source = pkgs.writeShellScript "git-test-transport" ''
            export SSH_ORIGINAL_COMMAND="$2"
            exec su git -c git-only
          '';
        };
      };
      testScript = ''
        machine.wait_for_unit("sanctum-git-init.service")
        machine.wait_for_unit("sshd.service")
        machine.succeed("test $(stat -c %U:%G:%a /var/lib/git) = root:git:750")
        machine.succeed("test $(stat -c %U:%G:%a /var/lib/git/fixture.git) = git:git:700")
        machine.succeed("git init -b master /tmp/source && git -C /tmp/source -c user.name=test -c user.email=test@example.org commit --allow-empty -m initial")
        transport = "GIT_SSH_VARIANT=simple GIT_SSH=/etc/git-test-transport git"
        machine.succeed(transport + " -C /tmp/source push git@fixture:fixture.git master")
        machine.succeed("systemctl restart sanctum-git-init.service")
        machine.succeed(transport + " clone git@fixture:fixture.git /tmp/copy")
        machine.succeed("test $(git -C /tmp/copy rev-parse HEAD) = $(git -C /tmp/source rev-parse HEAD)")
        machine.fail("su git -c git-only")
        machine.fail(transport + " ls-remote git@fixture:unlisted.git")
      '';
    };
  };
}

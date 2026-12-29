{
  lib,
  node,
  custom,
  reduced,
  extend,
}: let
  inherit (node) config pkgs;
  keys = import ../hosts/tai-lung/_ssh-keys.nix {inherit lib;};
  selected = keys.resolve config.access.sshKeys;
  original = {
    admin = ["server"];
    deploy = ["deploy"];
    operator = [];
    git = [];
  };
  initial = keys.resolve original;
  public = file: lib.removeSuffix "\n" (builtins.readFile file);
  rejects = names: !(builtins.tryEval (builtins.deepSeq (keys.resolve names) true)).success;
  denied = module:
    lib.any (check: !check.assertion && lib.hasPrefix "Tai Lung requires a recovery key" check.message)
    (extend module).assertions;
  demo = "${pkgs.path}/nixos/tests/initrd-network-ssh/id_ed25519.pub";
  admin = ctx: ctx.users.users.${ctx.features.user-account.name};
  accounts = ctx: let
    inherit (ctx.users) users;
    deploy = ctx.features.deploy-rs.server;
    operator = users.operator;
    owner = admin ctx;
    browsec = ctx.sanctum.media.browsec;
    groups =
      lib.optional ctx.access.wheel "wheel"
      ++ lib.optional (ctx.access.wheel && ctx.networking.networkmanager.enable) "networkmanager"
      ++ lib.optional (browsec.enable && lib.elem ctx.features.user-account.name browsec.operators) "browsec-operators";
    tools = with pkgs; [ghostty.terminfo git jujutsu jjui ctx.environment.editorPackage];
  in
    assert owner.isNormalUser && owner.description == "${ctx.features.user-account.name}'s account";
    assert owner.openssh.authorizedKeys.keys == selected.admin;
    assert owner.extraGroups == groups;
    assert owner.shell == pkgs.bashInteractive && owner.packages == [];
    assert ctx.environment.sessionVariables.EDITOR == baseNameOf (lib.getExe ctx.environment.editorPackage);
    assert lib.filter (package: lib.elem package tools) ctx.environment.systemPackages == tools;
    assert operator.isNormalUser && operator.homeMode == "0700" && operator.hashedPassword == "!" && operator.extraGroups == [];
    assert (users ? ${deploy.user}) == deploy.enable;
    assert !deploy.enable || (users.${deploy.user}.isNormalUser && users.${deploy.user}.extraGroups == ["wheel"] && users.${deploy.user}.hashedPassword == "!" && users.${deploy.user}.openssh.authorizedKeys.keys == deploy.authorizedKeys);
    assert !ctx.sanctum.git.enable || (users.git.isSystemUser && users.git.extraGroups == [] && users.git.openssh.authorizedKeys.keys == ctx.sanctum.git.authorizedKeys); true;
in
  assert initial.admin == [(public ../hosts/tai-lung/keys/server.pub)];
  assert initial.deploy == [(public ../hosts/tai-lung/keys/deploy.pub)];
  assert initial.git == [] && initial.operator == [] && keys.distinct initial;
  assert rejects (original // {admin = [];});
  assert rejects (original // {deploy = ["../server"];});
  assert rejects (original // {deploy = ["deploy" "deploy"];});
  assert rejects (original // {operator = ["server"];});
  assert rejects (original // {git = ["deploy"];});
  assert rejects (original // {extra = [];});
  assert rejects (removeAttrs original ["git"]);
  assert denied {
    features.deploy-rs.server.authorizedKeys = lib.mkForce [(public demo)];
    users.users.operator.openssh.authorizedKeys.keys = lib.mkForce ["${public demo} operator"];
  };
  assert denied {users.users.operator.openssh.authorizedKeys.keyFiles = [demo];};
  assert lib.all accounts [config custom reduced];
  assert config.features.deploy-rs.server.authorizedKeys == selected.deploy;
  assert config.users.users.operator.openssh.authorizedKeys.keys == selected.operator;
  assert config.sanctum.git.authorizedKeys == selected.git;
  assert !(custom.users.users ? server) && (admin custom).home == "/srv/operator";
  assert custom.users.users.operator.openssh.authorizedKeys.keys == [(public "${pkgs.path}/nixos/tests/initrd-network-ssh/ssh_host_ed25519_key.pub")];
  assert custom.features.deploy-rs.server.authorizedKeys == [(public demo)];
  assert reduced.users.users.operator.openssh.authorizedKeys.keys == [] && !(reduced.users.users ? deploy); true

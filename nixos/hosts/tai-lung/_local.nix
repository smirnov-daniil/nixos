{
  wheel = true;
  lan = "enp3s0";
  meshRouting = "none";
  meshOpenFirewall = true;
  trustMeshInterface = true;
  meshSsh = false;
  acceptMeshDns = false;
  deployFrom = ["lan" "mesh"];
  deployActivationOnly = true;
  operatorUnits = true;
  minecraftVersion = "1_21";
  sshKeys = {
    admin = ["server"];
    deploy = ["deploy"];
    operator = [];
    git = [];
  };
}

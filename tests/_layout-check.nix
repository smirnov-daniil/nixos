root: let
  inherit (import ../tools/_sources.nix) sourceFiles layoutRoots legacyHosts validHostName outsideSecrets;
  entries = builtins.readDir root;
  relative = path: builtins.substring (builtins.stringLength (toString root) + 1) (-1) (toString path);
  descend = path:
    if outsideSecrets path
    then true
    else let
      names = builtins.readDir path;
      allowed = name:
        names.${name}
        == "regular"
        && builtins.match "(\\.sops\\.yaml|secrets\\.yaml|[^/]+\\.enc\\.yaml|secretspec\\.toml)" name != null;
      invalid = builtins.filter (name: !allowed name) (builtins.attrNames names);
    in
      if invalid == []
      then false
      else throw "Unexpected file in host secrets: ${relative path}/${builtins.head invalid}";
  files = builtins.concatMap (name:
    if entries.${name} or null == "directory"
    then map relative (sourceFiles descend (root + "/${name}"))
    else [])
  layoutRoots;
  classify = file: let
    hostPath = builtins.match "hosts/([^/]+)(/.*)" file;
    hostNix =
      if hostPath == null
      then builtins.elem file ["hosts/_lib.nix" "hosts/_lan-plan.nix" "hosts/_home-lan.nix" "hosts/_secrets.nix"]
      else let
        name = builtins.head hostPath;
      in
        builtins.elem name legacyHosts || (validHostName name && path == "/default.nix");
    path =
      if hostPath == null
      then file
      else builtins.elemAt hostPath 1;
  in
    if builtins.match ".*/(tests?/.*|test_.*|tst_.*|test\\..*|.*\\.test\\..*)" path != null
    then "Move test to tests/: ${file}"
    else if builtins.match "hosts/.*" file != null && builtins.match ".*\\.(nix|md)" file == null
    then "Move reusable code and assets out of hosts/: ${file}"
    else if builtins.match "hosts/.*\\.nix" file != null && !hostNix
    then "Move host implementation out of hosts/: ${file}"
    else if builtins.match "profiles/.*" file != null && builtins.match "profiles/[^/]+\\.(nix|md)" file == null
    then "Profiles contain only data and documentation: ${file}"
    else null;
  issues = paths: builtins.filter (x: x != null) (map classify paths);
  errors = issues files;
in
  assert issues ["profiles/personal.nix" "hosts/test/default.nix" "packages/example/main.py" "nixos/base/_options.nix"] == [];
  assert builtins.length (issues [
    "hosts/example/start.sh"
    "hosts/example/configuration.nix"
    "hosts/bad.name/default.nix"
    "hosts/helper.nix"
    "profiles/run.sh"
    "openwrt/tests/module.nix"
    "packages/example/test.py"
    "nixos/feature/tests/example.nix"
  ])
  == 8;
    if errors == []
    then true
    else throw (builtins.concatStringsSep "\n" errors)

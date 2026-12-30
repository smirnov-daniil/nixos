root: let
  inherit (import ../tools/sources.nix) sourceFiles layoutRoots validHostName outsideSecrets;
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
      then builtins.match "hosts/(default|secrets)\\.nix" file != null
      else let
        name = builtins.head hostPath;
      in
        validHostName name && builtins.match "/[a-zA-Z0-9][a-zA-Z0-9_-]*\\.nix" path != null;
    path =
      if hostPath == null
      then file
      else builtins.elemAt hostPath 1;
  in
    if builtins.match ".*/(tests?/.*|test_.*|tst_.*|test\\..*|.*\\.test\\..*)" path != null
    then "Move test to tests/: ${file}"
    else if builtins.match "hosts/.*" file != null && builtins.match "hosts/[^/]+/keys/[^/]+\\.pub" file == null && builtins.match ".*\\.(nix|md)" file == null
    then "Move reusable code and assets out of hosts/: ${file}"
    else if builtins.match "hosts/.*\\.nix" file != null && !hostNix
    then "Unexpected host module: ${file}"
    else if builtins.match "profiles/.*" file != null && builtins.match "profiles/[^/]+\\.(nix|md)" file == null
    then "Profiles contain only data and documentation: ${file}"
    else null;
  issues = paths: builtins.filter (x: x != null) (map classify paths);
  hosts =
    if entries.hosts or null == "directory"
    then builtins.readDir (root + "/hosts")
    else {};
  checkHost = name: let
    dir = builtins.readDir (root + "/hosts/${name}");
  in
    if hosts.${name} == "regular" || builtins.substring 0 1 name == "."
    then []
    else if hosts.${name} != "directory" || !validHostName name
    then ["Invalid host directory: hosts/${name}"]
    else map (file: "Expected regular hosts/${name}/${file}") (builtins.filter (file: dir.${file} or null != "regular") ["default.nix" "hardware.nix"]);
  errors =
    issues files
    ++ (
      if entries ? hosts && entries.hosts != "directory"
      then ["Expected a regular hosts directory"]
      else []
    )
    ++ builtins.concatMap checkHost (builtins.attrNames hosts)
    ++ builtins.filter (msg: msg != null) (map (platform:
      if entries.${platform} or null == "directory" && (builtins.readDir (root + "/${platform}")) ? hosts
      then "Unexpected second host tree: ${platform}/hosts"
      else null) ["nixos" "openwrt"]);
in
  assert issues ["profiles/theme.nix" "hosts/test/default.nix" "packages/example/main.py" "nixos/base/_options.nix"] == [];
  assert builtins.length (issues [
    "hosts/example/start.sh"
    "hosts/example/nested/stray.nix"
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

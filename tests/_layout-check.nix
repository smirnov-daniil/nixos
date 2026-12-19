root: let
  inherit (import ../tools/_sources.nix) sourceFiles runtimeRoots;
  entries = builtins.readDir root;
  relative = path: builtins.substring (builtins.stringLength (toString root) + 1) (-1) (toString path);
  descend = path: builtins.match "hosts/[^/]+/secrets" (relative path) == null;
  files = builtins.concatMap (name:
    if entries.${name} or null == "directory"
    then map relative (sourceFiles descend (root + "/${name}"))
    else [])
  runtimeRoots;
  classify = file: let
    hostPath = builtins.match "hosts/[^/]+(/.*)" file;
    path =
      if hostPath == null
      then file
      else builtins.head hostPath;
  in
    if builtins.match ".*/(tests?/.*|test_.*|tst_.*|test\\..*|.*\\.test\\..*)" path != null
    then "Move test to tests/: ${file}"
    else if builtins.match "hosts/.*" file != null && builtins.match ".*\\.(nix|md)" file == null
    then "Move reusable code and assets out of hosts/: ${file}"
    else null;
  issues = paths: builtins.filter (x: x != null) (map classify paths);
  errors = issues files;
in
  assert issues ["hosts/example/configuration.nix" "hosts/test/default.nix" "packages/example/main.py" "nixos/base/_options.nix"] == [];
  assert builtins.length (issues ["hosts/example/start.sh" "packages/example/test.py" "nixos/feature/tests/example.nix"]) == 3;
    if errors == []
    then true
    else throw (builtins.concatStringsSep "\n" errors)

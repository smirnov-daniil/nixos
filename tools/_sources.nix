let
  ignored = name:
    builtins.match "(node_modules|__pycache__|result(-.*)?|devenv\\.local\\.(nix|yaml))" name != null;
  hidden = name: builtins.substring 0 1 name == ".";

  agentSources = {
    ".pi" = ["skills"];
    ".claude" = ["agents" "commands" "rules" "skills"];
    ".agents" = ["rules" "skills"];
  };

  # Never follow symlinks or traverse tool state when discovering modules.
  sourceFiles = descend: root: let
    entries = builtins.readDir root;
    visit = name: let
      path = root + "/${name}";
      type = entries.${name};
    in
      if ignored name || hidden name
      then []
      else if type == "directory"
      then
        if descend path
        then sourceFiles descend path
        else []
      else if type == "regular"
      then [path]
      else [];
  in
    builtins.concatMap visit (builtins.attrNames entries);
  runtimeRoots = ["hosts" "nixos" "packages"];
  nixFiles = root: builtins.filter (path: builtins.match ".*\\.nix" (builtins.baseNameOf path) != null) (sourceFiles (_: true) root);
in {
  inherit nixFiles sourceFiles runtimeRoots;

  hostNames = root: let
    hosts = root + "/hosts";
    entries =
      if (builtins.readDir root).hosts or null == "directory"
      then builtins.readDir hosts
      else {};
    selected = name:
      entries.${name}
      == "directory"
      && !ignored name
      && builtins.match "[a-zA-Z0-9_][a-zA-Z0-9_-]*" name != null
      && (builtins.readDir (hosts + "/${name}"))."default.nix" or null == "regular";
  in
    builtins.filter selected (builtins.attrNames entries);

  moduleFiles = root: let
    entries = builtins.readDir root;
    roots = ["tests"] ++ runtimeRoots;
    files = builtins.concatMap (name:
      if entries.${name} or null == "directory"
      then nixFiles (root + "/${name}")
      else [])
    roots;
  in
    builtins.filter (path: let
      name = builtins.baseNameOf path;
    in
      name
      != "flake.nix"
      && name != "devenv.nix"
      && builtins.substring 0 1 name != "_")
    files;

  # Includes uncommitted/new files, but not mutable runtime state or local env.
  # Unlike path:., this stays stable while devenv updates its SQLite databases.
  snapshot = root:
    builtins.path {
      path = builtins.toPath root;
      name = "flake-dev-source";
      filter = path: type: let
        name = builtins.baseNameOf path;
        parent = builtins.baseNameOf (builtins.dirOf path);
        top = builtins.dirOf path == toString root;
        resource = top && type == "directory" && (agentSources ? ${name} || name == ".github");
        policy = type == "regular" && ((top && name == ".gitignore") || (parent == "secrets" && name == ".sops.yaml"));
      in
        !ignored name
        && (!hidden name || resource || policy)
        && (!(agentSources ? ${parent}) || builtins.elem name agentSources.${parent})
        && !(builtins.dirOf path == "${toString root}/.claude/commands" && builtins.elem name ["flake-check.md" "flake-format.md"]);
    };
}

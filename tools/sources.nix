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
  walk = select: descend: root: let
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
        then walk select descend path
        else []
      else if type == "regular"
      then [path]
      else [];
  in
    builtins.concatMap visit (select entries);
  sourceFiles = walk builtins.attrNames;
  moduleEntries = entries:
    if entries."default.nix" or null == "regular"
    then ["default.nix"]
    else builtins.attrNames entries;
  layoutRoots = ["modules" "hosts" "profiles" "nixos" "openwrt" "packages"];
  isNix = path: builtins.match ".*\\.nix" (builtins.baseNameOf path) != null;
  outsideSecrets = path: builtins.baseNameOf path != "secrets" || builtins.baseNameOf (builtins.dirOf (builtins.dirOf path)) != "hosts";
  nixFiles = root: builtins.filter isNix (sourceFiles outsideSecrets root);
  validHostName = name: !ignored name && builtins.match "[a-zA-Z0-9_][a-zA-Z0-9_-]*" name != null;
  hostNames = root: let
    hosts = root + "/hosts";
    entries =
      if (builtins.readDir root).hosts or null == "directory"
      then builtins.readDir hosts
      else {};
    selected = name:
      entries.${name}
      == "directory"
      && validHostName name
      && (builtins.readDir (hosts + "/${name}"))."default.nix" or null == "regular";
  in
    builtins.filter selected (builtins.attrNames entries);

  under = collect: root: name:
    if (builtins.readDir root).${name} or null == "directory"
    then collect (root + "/${name}")
    else [];
in {
  inherit nixFiles sourceFiles layoutRoots hostNames validHostName outsideSecrets;

  dataFiles = root:
    under nixFiles root "profiles"
    ++ map (name: root + "/hosts/${name}/default.nix")
    (hostNames root);

  moduleFiles = root: let
    files = builtins.concatMap (under (walk moduleEntries outsideSecrets) root) ["tests" "modules" "nixos" "packages"];
  in
    builtins.filter (path: let
      name = builtins.baseNameOf path;
    in
      isNix path
      && name != "flake.nix"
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

let
  ignored = name:
    builtins.match "(\\.git|\\.jj|\\.devenv|\\.direnv|\\.skillopt-sleep|\\.tasks|node_modules|__pycache__|result(-.*)?|devenv\\.local\\.(nix|yaml)|\\.env(\\..*)?)" name != null;

  agentSources = {
    ".pi" = ["skills"];
    ".claude" = ["agents" "commands" "rules" "skills"];
    ".agents" = ["rules" "skills"];
  };

  # Never follow symlinks or traverse tool state when discovering modules.
  nixFiles = root: let
    entries = builtins.readDir root;
    visit = name: let
      path = root + "/${name}";
      type = entries.${name};
    in
      if ignored name || builtins.substring 0 1 name == "."
      then []
      else if type == "directory"
      then nixFiles path
      else if type == "regular" && builtins.match ".*\\.nix" name != null
      then [path]
      else [];
  in
    builtins.concatMap visit (builtins.attrNames entries);
in {
  inherit nixFiles;

  moduleFiles = root: let
    entries = builtins.readDir root;
    roots = ["checks" "hosts" "nixos" "packages"];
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
      filter = path: _type: let
        name = builtins.baseNameOf path;
        parent = builtins.baseNameOf (builtins.dirOf path);
      in
        !ignored name
        && (!(agentSources ? ${parent}) || builtins.elem name agentSources.${parent})
        && !(builtins.dirOf path == "${toString root}/.claude/commands" && builtins.elem name ["flake-check.md" "flake-format.md"]);
    };
}

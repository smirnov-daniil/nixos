let
  names = ["kakoune" "helix"];
  selected = (import ../../profiles/personal.nix).roles.editor;
in {
  inherit names;
  default = packages:
    assert builtins.elem selected names;
      packages.${selected};
}

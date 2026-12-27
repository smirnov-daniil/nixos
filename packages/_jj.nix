{pkgs}:
pkgs.jujutsu.overrideAttrs (previous: {
  patches = (previous.patches or []) ++ [./jj-system-defaults.patch];
})

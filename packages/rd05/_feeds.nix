{pkgs}: let
  feed = name: rev: sha256: {
    inherit name rev;
    tree = pkgs.fetchzip {
      name = "source";
      extension = "tar.gz";
      url = "https://codeload.github.com/openwrt/${name}/tar.gz/${rev}";
      inherit sha256;
    };
  };
in [
  (feed "packages" "c18bce5f9323f7767651024bbb6849ac161d1dac" "1gngxhvjzh5qrg6a3rfdkgxjn1s4hs54adkf00as6cfa8vczxj2g")
  (feed "luci" "b8921ddb13b104fde317ae3c4bc5dd1bed2a9620" "0f9nynjkr30klzdy07zf6rpxl2n2qmaj21skd9rvk20cj1giaj4z")
  (feed "routing" "6310a34d521da859ad577ab734afef85304c25d8" "1vibxjqr5qa831205zwn3limglnzz2j2xknrpx80hvdrqapj1i1k")
  (feed "telephony" "695f4f4a733dfaf10922d24bf9dbdfd509b8a6d4" "1mz3k45z0h90r5086llq1q5gma1xvix7nxsq7gr25p5a1bq3jcaq")
]

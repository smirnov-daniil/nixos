lib: let
  failures = services: let
    registry = lib.evalModules {
      modules = [
        lib.genericModules.assertions
        ../nixos/features/sanctum/_core-options.nix
        {
          sanctum = {
            inherit services;
            reservedDomains = ["example.org" "remote.example.org"];
          };
        }
      ];
    };
  in
    map (item: item.message) (builtins.filter (item: !item.assertion) registry.config.assertions);
  web = {
    enable = true;
    domain = "web.example.org";
    port = 8080;
  };
  custom = {
    enable = true;
    domain = "custom.example.org";
    reverseProxy = false;
  };
  missingPort = ["sanctum.services.web: a generic reverse proxy requires a nonzero port."];
  duplicate = domain: ["sanctum: domain '${domain}' is claimed more than once."];
in
  assert failures {
    inherit web custom;
    disabled.domain = web.domain;
  }
  == [];
  assert failures {web = removeAttrs web ["port"];} == missingPort;
  assert failures {web = web // {port = 0;};} == missingPort;
  assert failures {
    inherit web;
    other = web // {port = 8090;};
  }
  == duplicate web.domain;
  assert failures {
    inherit web;
    other = custom // {domain = "WEB.example.org.";};
  }
  == duplicate web.domain;
  assert failures {
    inherit web;
    other = web // {domain = "other.example.org";};
  }
  == ["sanctum: TCP port 8080 must be nonzero and unique for other, web."];
  assert failures {web = web // {domain = "example.org";};} == duplicate "example.org";
  assert failures {remote = custom // {domain = "remote.example.org";};} == duplicate "remote.example.org"; true

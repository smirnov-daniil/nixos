{
  flake ? let
    source = (import ./_sources.nix).snapshot (toString ../.);
  in
    builtins.getFlake ("path:" + builtins.unsafeDiscardStringContext source),
}: let
  inherit (builtins) attrNames concatStringsSep filter map;
  names = values: concatStringsSep ", " (map (name: "`${name}`") values);
  section = title: attrs: "## ${title}\n\n${names (attrNames attrs)}\n";
  systems = attrNames flake.packages;
  registry = host: let
    services = flake.nixosConfigurations.${host}.config.sanctum.services or {};
    enabled = filter (name: services.${name}.enable) (attrNames services);
  in
    if enabled == []
    then []
    else ["## Sanctum: ${host}\n\n${names enabled}\n"];
  perSystem = system: let
    checks = flake.checks.${system};
    group = pattern: filter (name: builtins.match pattern name != null) (attrNames checks);
    modules = group "nixos-module-.*";
    enabled = group "nixos-enabled-.*";
    other = builtins.removeAttrs checks (modules ++ enabled);
  in [
    (section "packages.${system}" flake.packages.${system})
    (section "checks.${system}" other)
    "### Проверки модулей\n\n${names modules}\n"
    "### Проверки включённых модулей\n\n${names enabled}\n"
  ];
in
  concatStringsSep "\n" (
    [
      "# Что экспортирует flake\n\n[Как пользоваться каталогом и обновлять его](README.md#каталог). Список описывает конфигурацию в репозитории, а не состояние работающих машин. Разделы Sanctum перечисляют включённые записи реестра, а не все службы systemd.\n"
      (section "nixosConfigurations" flake.nixosConfigurations)
      (section "openwrtConfigurations" flake.openwrtConfigurations)
      (section "openwrtModules" flake.openwrtModules)
      (section "deploy.nodes" flake.deploy.nodes)
      (section "modules.nixos" flake.modules.nixos)
      (section "nixosModules" flake.nixosModules)
      (section "wrappersModules" flake.wrappersModules)
    ]
    ++ builtins.concatMap registry (attrNames flake.nixosConfigurations)
    ++ builtins.concatMap perSystem systems
  )

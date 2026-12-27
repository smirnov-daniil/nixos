# Проект рефакторинга flake

Этап 2 согласован 2026-12-26. База `13e9cbf26118e084345c82560baf661190e15c72`. Здесь описана целевая схема. Текущее состояние см. в журнале и [правилах изменений](../README.md#change-rules). Этот файл нужен до последнего шага: сюда записываем ревизии, сравнения и решения.

Хост выбирает, **что** должно работать. Например, чтобы сменить терминал Gru, достаточно заменить `roles.terminal = "ghostty"` на `"foot"`. Список модулей, горячие клавиши, аргументы запуска, Quickshell и меню при этом не правим. Как запустить команду в Foot, знает только его адаптер. Замена роли не удаляет программу, если её независимо выбрали для другой задачи.

## Границы и решения

| Вопрос | Вариант A | Вариант B | Выбор и цена |
| --- | --- | --- | --- |
| Как передать общее значение? | Чистые данные профиля, явные аргументы нужным функциям, результат передаёт системный модуль | Единый `config.preferences` через NixOS и `specialArgs` для потребителей | A для пакетов и межсистемных данных. Больше явных аргументов, зато работает с одним `pkgs`. Внутри NixOS брать итоговый `config` владельца: пользователь, порты, интерфейсы. B заставил бы дублировать значения для standalone или тянуть хост в пакет. |
| Где заканчивается обёртка? | В обёртке своя конфигурация и CLI; интеграция передаёт подготовленные действия, автозапуск, пути к программам | В одной обёртке собрать всю сессию, включая соседние программы и их выбор | A. Можно проверить один пакет и заменить соседний без его форка. Нужны явные адаптеры. B короче для одной сессии, но дублирует меню и запуск во второй. |
| Какую библиотеку оставить? | `Lassulus/wrappers`: `wrapPackage`, `wrapModule`, `wrapperModules.*.apply … .wrapper`; уже CLI, Zsh, Ghostty, Helix и Quickshell | `BirdeeHub/nix-wrapper-modules`: `wrappers.niri.wrap`, готовая схема Niri/KDL и модуль flake-parts | A по умолчанию для новых обёрток. Оставить B для Niri: перенос ради одной библиотеки меняет генератор, зависимости и публичный API. Ни новой фасадной библиотеки, ни массовой перепаковки. Исключить B можно после доказанной эквивалентности KDL, запуска и экспортов отдельным решением. |
| Как хост выбирает модули? | Короткий явный список имён и значения ролей; связывание до вычисления NixOS | Импортировать все модули, каждому добавить `enable` и `mkIf` | A: отсутствие модуля убирает его предпосылки. Опечатку ловим при выборе. B даёт одинаковую схему, но тянет чужие опции, конфликты и приватные зависимости. Не выбирать модули по наличию одноимённого блока настроек. |

Переносимая программа имеет собственный вход в `packages`. Локальный `config` библиотеки обёрток допустим, `nixosConfigurations` и доступ к NixOS из неё запрещены. Системный демон начинает с `services.*` или `programs.*`. Свой модуль нужен для дополнительной политики, а не для переименования upstream. Связь двух программ живёт отдельно от обеих. У самостоятельного компонента проверяем включённый и выключенный варианты, у интеграции ещё и отсутствие одной стороны. Никаких менеджеров зависимостей, кода из строк, генерации файлов хостов или общего класса плагинов.

### Что нужно изменить в правилах

1. В [AGENTS.md](../AGENTS.md), Architecture и правиле 2 README, а также в `extend-dendritic-nix-flake` заменить обязанность держать три модуля в `hosts/<name>`. Там остаётся `default.nix` с данными, документация и зашифрованные `secrets/` с политикой SOPS. `profiles/` содержит только общие данные. Логику, железо, привязки секретов и экспорт вынести из обоих каталогов. Исключение для секретов касается только зашифрованных файлов и политики SOPS/SecretSpec, не кода и не расшифровки.
2. Развести в `tools/_sources.nix` проверяемые корни и автоимпорт. Итоговые корни `moduleFiles`: `tests`, `nixos`, `packages`. `profiles` и `hosts` проверять как данные, `openwrt` импортировать явно, включить их в проверку размещения и форматирование. `hostNames` по-прежнему находит только обычный `hosts/<name>/default.nix`. Сохранить фильтры, snapshot, `parts.nix`, `theme.nix`, правила для `_*.nix` и flake-parts. Переходный фильтр исключает только уже переведённые каталоги, удаляем его с последним хостом. Обновить положительные и отрицательные фикстуры `tests/tools/test_devenv.py`, `tests/_layout-check.nix` и документацию в том же шаге.
3. Сохранить три публичных модуля NixOS на машину, но вынести экспорт в `nixos/hosts/<name>/{default,configuration,hardware}.nix`. Три разных файла важны: `flake.nix` присваивает `key = module._file`, одинаковые ключи склеят импорты. `default` компонует два других и создаёт `nixosConfigurations.<name>`. OpenWrt получает отдельный явный импорт `openwrt/hosts/slade/default.nix` из `parts.nix`, с прежними двумя `openwrtModules` и `openwrtConfigurations.slade`. Не добавлять `nixosConfigurations.slade`.

Остальные [правила](../README.md#change-rules) сохраняются, включая явный выбор привилегий, записи в личные файлы и публичного доступа, запрет второго владельца состояния. Если изменение потребует нового исключения, остановиться и согласовать его до правки.

### Формат данных

Разрешены только наборы, списки, строки без интерполяции, числа, `true`, `false`, `null`. Включая вложенные поля. CI проверяет синтаксическое дерево исходников до импорта (например, через rnix, добавив проверку с парсером из закреплённого nixpkgs на шаге 01): разрешительный список узлов, статические ключи, без `rec`, выражений, путей, `import` и функций. Проверка только результата `toJSON` пропустит `let` и вычисления. Отдельно проверить неизвестные поля, ссылки с `..`, типы, дубликаты, пустые списки сессий и несовместимости. В NixOS `networking.hostName` берётся из имени каталога вместо ручного `preferences.hostname`. В OpenWrt проверяем совпадение имени каталога и `lan.hostname`.

| Поле | Тип и владелец | Правило |
| --- | --- | --- |
| `platform` | `nixos` или `openwrt`, вход экспорта | Ровно одна платформа, совпадает с экспортом. NixOS остаётся `x86_64-linux`. |
| `profiles` | список известных имён, только в хосте | Один уровень, без наследования профилей профилями. |
| `modules` | список имён компонентов этой платформы | Только разрешённые листья и явно выбранные интеграции. Сохранить порядок, отклонить повтор. Железо подключает экспорт машины. |
| `roles` | набор одиночных селекторов, см. ниже | На роль максимум одно значение в каждом источнике. Два профиля с одним полем ошибочны. Явное значение машины заменяет одно значение профиля. |
| `sessions` | непустой упорядоченный список имён композиторов | Только графические машины. Замена целиком. Каждое имя уникально. |
| `settings` | данные в именах опций целевой системы | Передать отдельным модулем на источник. Не сливать через `//`. Статические определения совпадающих листьев отклонять; повторно используемые значения с настоящей вариацией задавать через локальный default модуля. |
| `local` | машинные факты и явные решения о доступе | Обычная деструктуризация в конкретной интеграции, без свободного `attrsOf anything` и общей копии опций. Не принимать неизвестные поля. |

`settings` не передаём в систему как произвольный модуль. На входе разрешены статические пути прямых настроек из примеров соответствующей платформы и подключённых компонентов. Их типы проверяет сама целевая система. Список допустимых путей рядом с адаптером ограничивает источник, не повторяет схему типов. Профилю нельзя выдавать полномочия машины. В частности, только хост выбирает открытые порты, EULA и `openFirewall`. Вклад профиля или хоста через `users.*`, `security.*`, `systemd.*`, `imports`, `_module`, `networking.firewall.trustedInterfaces`, настройки исполнителей, `sanctum.services`, `allowedNetworks` или alias того же поля отвергаем до слияния. Запрещены также попытки передать `_type` и служебные поля модулей на любой глубине. Для новой прямой настройки расширяем список у владельца, без добавления `mkOption`.

Для Tai Lung `public` и `private` не пересекаются, не допускают повторов и неизвестных имён. Множество опубликованных сервисов с пустым ACL должно в точности совпадать с **включённой** частью `public`. Приватный сервис требует непустого соответствующего ACL. Проверять итоговую конфигурацию, включая отдельные vhost. Оставить штатные закрытые defaults для остальных. Не полагаться на `mkDefault []` как на проверку доступа. Тесты: оба списка содержат один сервис, ACL через alias, подмена пакета роли, выдача wheel или sudo из профиля, подмена ключа, пустой список разрешённых источников и несовпадение вычисленного ACL с политикой машины. Все случаи отклонить с именем конфликтующего поля. Для внешнего импорта листа вне этих машин сохраняются его обычные опции.

Профиль даёт данные, а не готовый NixOS-модуль. `profiles/home-lan.nix` и `profiles/theme.nix` читают только соответствующие реализации. Список профилей машины не открывает произвольные файлы. Сначала разрешить имена по небольшому явному набору, затем подключить модули, потом вычислить их опции. Имя в `modules` означает импорт, а не неявное включение. Так, `solaar` подключает лист, а `features.solaar.enable` включает службу. `local` разрешён только у машины. Защищённые решения принимаются в её данных, не из default профиля. Никаких `imports` от `config`. Проверять, что потребитель роли получает ровно один результат; пустой выбор допустим только там, где функция отключаема. Не делать из селектора ещё и параллельную `mkOption`.

## Пять хостов целиком

Каждый следующий блок для машины задаёт весь её `default.nix`. Это проект файлов, не патч. Имена в `modules` обозначают выбранное поведение, включая действия, которые сейчас неявно приходят с `general` и `desktop`. Политики, одинаковые у всех пользователей компонента, перечислены в карте переноса. Три общих профиля:

`profiles/system.nix` для четырёх NixOS до шага 22:

```nix
{
  modules = ["nix" "net"];
  settings.networking.networkmanager.enable = true;
}
```

`profiles/personal.nix` для трёх рабочих окружений:

```nix
{
  modules = ["environment" "nh-clean"];
  roles = { shell = "zsh"; editor = "kakoune"; };
  settings = {
    preferences.user.name = "ds2";
    system.stateVersion = "25.11";
  };
}
```

`profiles/home-lan.nix` для Slade, Tai Lung и потребителей LAN:

```nix
{
  hostname = "slade";
  subnet = 31;
  dhcpStart = 6;
  dhcpLimit = 249;
  leaseHours = 12;
  spare = 5;
  hosts = {
    tai-lung = { address = 2; mac = "4c:cc:6a:7e:63:d0"; broadcast = true; };
    gru = { address = 3; mac = "84:7b:57:f4:21:94"; };
    vilgax = { address = 4; mac = "fc:34:97:a4:40:cc"; };
  };
}
```

`stateVersion` фиксирует историю установки, не версию nixpkgs. При расхождении вынести в конкретные машины, не обновлять весь профиль. Ниже показано состояние без намеренных изменений: зона только у Gru и Tai Lung, у Aku и Lich `null`. На шаге 22 удалить `settings.time.timeZone` у Gru и Tai Lung. Единственное новое определение после этого в `profiles/system.nix`:

```diff
   settings.networking.networkmanager.enable = true;
+  settings.time.timeZone = "Europe/Moscow";
```

Так меняется только итоговая зона на Aku и Lich. Пока Tai Lung не переведён на данные, убрать его старое назначение лишь при замене на общий источник.

### Aku

```nix
{
  platform = "nixos";
  profiles = ["system" "personal"];
  modules = ["wsl" "vm" "deploy-rs-initiator"];
  local = { wheel = true; incusAdmin = true; };
  settings.features.deploy-rs.initiator.enable = true;
}
```

WSL берёт имя, uid и gid из итогового пользователя. Доступ Incus только при включённом Incus; не терять проверку существования пользователя, preseed, мост, пул и firewall. `wheel` указан явно; группу NetworkManager интеграция добавляет по итоговому `networkmanager.enable` для выбранного администратора.

### Lich

```nix
{
  platform = "nixos";
  profiles = ["system" "personal"];
  modules = ["wsl" "wsl-no-wifi"];
  local.wheel = true;
}
```

`wsl-no-wifi` оставляет `type:wifi` неуправляемым и принудительно выключает wireless и iwd только на Lich. Не переносить это ограничение на Aku. Bind mount `/workspace` зависит от `/mnt/z` в железе Lich.

### Gru

```nix
{
  platform = "nixos";
  profiles = ["system" "personal"];
  modules = [
    "intel" "desktop" "display-mirror" "apps" "solaar" "wireguard"
    "deploy-rs-initiator"
  ];
  sessions = ["niri"];
  roles = {
    terminal = "ghostty";
    browser = "zen";
    notifications = "quickshell";
    bypass = "browsec-desktop";
    mesh = "tailscale";
  };
  settings = {
    time.timeZone = "Europe/Moscow";
    desktop-session.loginManager = "greetd";
    features.apps.enable = true;
    features.solaar.enable = true;
    features.deploy-rs.initiator.enable = true;
    services.fstrim.enable = true;
    services.fwupd.enable = true;
    services.thermald.enable = true;
    zramSwap.enable = true;
  };
  local = {
    wheel = true;
    polkitExec = true;
    meshRouting = "client";
    bypassSource = "ru";
    tunnels = ["wg0"];
    solaar = { keyboard = "C2A1F3DE"; mouse = "64E42C7A"; from = 1; to = 0; };
  };
}
```

Здесь `desktop` обозначает выбор сессии, GTK, PipeWire, шрифтов и Bluetooth. Для хоста использовать эти части без повторного назначения NetworkManager и зоны. Публичный агрегат `desktop` сохраняет старые defaults при самостоятельном импорте. Авторизация pkexec требует явного согласия машины, при отказе не ослаблять защиту. Портал GTK, polkit, soteria, UPower и power-profiles-daemon системные. Отдельный адаптер связывает Solaar CHANGE_HOST с уходом с хоста 1 на 0 для двух устройств. Туннель `wg0` в NetworkManager независим от роли сети между машинами. Выбор `sessions = ["umbriel" "niri"]` меняет сессию по умолчанию; `["umbriel"]` исключает Niri, его render device, kanshi и Mod+P.

### Tai Lung

```nix
{
  platform = "nixos";
  profiles = ["system"];
  modules = [
    "server-account" "intel" "deploy-rs-server" "rex-session" "sanctum"
    "operator" "media-storage" "minecraft" "always-on" "openvpn-manual"
  ];
  roles = {
    shell = "bash";
    editor = "kakoune";
    mesh = "tailscale";
    bypass = "browsec-media";
  };
  local = {
    wheel = true;
    lan = "enp3s0";
    meshRouting = "none";
    meshOpenFirewall = true;
    trustMeshInterface = true;
    meshSsh = false;
    acceptMeshDns = false;
    sshKeys = { admin = ["server"]; deploy = ["deploy"]; operator = []; git = []; };
    deployFrom = ["lan" "mesh"];
    deployActivationOnly = true;
    operatorUnits = true;
    private = ["homepage" "ttyd" "updaterr"];
    public = [
      "cockpit" "microbin" "skinem" "vaultwarden" "navidrome" "feishin"
      "bazarr" "jellyfin" "jellyseerr" "lidarr" "prowlarr" "qbittorrent" "radarr" "sonarr"
    ];
    gitFrom = ["mesh"];
    pecuniaMeshPort = 9444;
    bypassSource = "ru";
    bypassCountry = "de";
    mediaOperators = ["admin"];
    musicFrom = ["gateway"];
    prowlarr.indexers = {
      noname = ["NoNaMe Club" "NoNaMe ClubL" "NNM-Club"];
      rutracker = ["RuTracker" "RuTracker.org"];
    };
    prowlarr.flareSolverrIndexers = ["noname" "rutracker"];
    musicFetch.albumIndexers = ["noname" "rutracker"];
    skinem = {
      relay = "https://skinem-telegram-relay.danogun.workers.dev";
      groups = "1";
      loginClientId = "7528531098";
    };
    minecraftVersion = "1_21";
  };
  settings = {
    time.timeZone = "Europe/Moscow";
    system.stateVersion = "25.05";
    hardware.bluetooth = { enable = true; powerOnBoot = false; };
    preferences.user.name = "server";
    features.rex-session.enable = true;
    networking = {
      firewall = {
        enable = true;
        allowedTCPPorts = [1234];
        allowedUDPPorts = [500 4500 1701];
        checkReversePath = "loose";
      };
      interfaces.wlan0.useDHCP = false;
    };
    services = {
      openssh = {
        enable = true;
        settings = { PasswordAuthentication = false; KbdInteractiveAuthentication = false; };
      };
      blueman.enable = true;
      recyclarr.schedule = "Sun *-*-* 05:15:00";
      scrutiny.collector.schedule = "*-*-* 06,18:10:00";
      btrfs.autoScrub = { enable = true; interval = "Sun *-*-01..07 04:00:00"; };
      minecraft-servers = {
        enable = true;
        eula = true;
        openFirewall = true;
        servers.minecraft-server = {
          enable = true;
          serverProperties = { gamemode = "survival"; difficulty = "hard"; simulation-distance = 32; };
          jvmOpts = "-Xmx6G -Xms2G";
        };
      };
    };
    zramSwap = { enable = true; algorithm = "lz4"; memoryPercent = 100; priority = 999; };
    sanctum = {
      displayName = "Tai Lung";
      domain = "ssmirnovd.online";
      nginx = { enable = true; acmeEmail = "ssmirnovd@bk.ru"; sshOverTls.enable = true; };
      ttyd.enable = true;
      cockpit.enable = true;
      croc.enable = true;
      git = { enable = true; repositories = ["nixos" "pecunia" "tributum" "browsec-headless"]; };
      pecunia = { enable = true; api.enable = true; bot.enable = true; };
      vaultwarden.enable = true;
      homepage = {
        enable = true;
        temperatureSensor = "Package id 0";
        overview = { enable = true; mediaWidgets = false; };
      };
      microbin.enable = true;
      skinem.enable = true;
      scrutiny.enable = true;
      uptime-kuma.enable = true;
      media = {
        enable = true;
        configureApplications = false;
        uids = {
          sonarr = 274; radarr = 275; lidarr = 306; qbittorrent = 989;
          jellyfin = 990; bazarr = 991; prowlarr = 293; seerr = 262;
        };
        gids = { media = 987; prowlarr = 287; seerr = 250; };
        backup.enable = true;
        beets.enable = true;
        report.enable = true;
        unpackerr.enable = true;
        yandexMusic.enable = true;
        recyclarr = {
          enable = true;
          instancePrefix = "tai";
          profileName = "Tai Lung 1080p";
          profiles = {
            radarr = "0896c29d74de619df168d23b98104b22";
            sonarr = "9d142234e45d6143785ac55f5a9e8dc9";
          };
        };
        musicFetch = { albumUid = 951; soulUid = 952; maxAlbums = 5; maxTracks = 20; reserveGiB = 100; };
        preferences = {
          applications = ["bazarr" "jellyfin" "lidarr" "radarr" "seerr" "sonarr"];
          extraVideoLibraries = ["Сериалы" "Series"];
        };
        trackfs = {
          enable = true;
          mappedAlbums = [
            "Metallica/72 Seasons" "Metallica/Death Magnetic" "Metallica/Reload"
            "Сектор Газа/Гуляй, мужик!" "Сектор Газа/Зловещие мертвецы" "Сектор Газа/Ядрена вошь"
          ];
        };
      };
      updaterr = {
        autoDownload = true;
        addGoblinTrack = true;
        minSeeders = 3;
        maxMovieGiB = 20;
        maxEpisodeGiB = 5;
      };
    };
  };
}
```

`sshKeys` ссылается на прежние наборы **публичных** ключей по назначению, не на новые ключи или имена аккаунтов. Отдельно проверять равенство каждого набора и запрет пересечений. Администратор, `operator` без групп и пароля, системный `git` и `deploy` различны. SSH оператора с пустым списком закрыт. В наборе администратора и deploy по одному ключу, у git и оператора по нулю. Сохранить allowlist юнитов оператора, ограничения по источнику, отсутствие forwarding, запрет TTY у deploy, sudo только для разрешённой активации, не общий NOPASSWD. Не перепутать отключённый Tailscale SSH с OpenSSH через tailnet. Узел deploy-rs выводится из **вычисленного** узла как сейчас: доступность OpenSSH, пользователь и запасной вариант с interactive sudo, порт SSH-over-TLS, identity, строгая проверка хоста, без agent forwarding, профиль root и откат.

`server-account` сохраняет штатный bash и системные ghostty.terminfo, Git, jj, jjui, Kakoune, `EDITOR=kak`. Рабочий bundle ему не назначается. `always-on` сохраняет panic 10, watchdog 30s/5min, запрет сна и настройки logind. OpenVPN остаётся ручным. Интеграция Minecraft берёт пакет из overlay и вычисляет TCP-порты только включённых серверов. Интерфейс LAN получает DHCP; от него зависят Homepage и сеть. `meshOpenFirewall` открывает порт самого Tailscale, отдельно от доверия к интерфейсу. `media-storage` задаёт `services.btrfs.autoScrub.fileSystems = [volumes.media]`, сейчас только `/srv/media`. При включённом Homepage интеграция привязывает и dashboard, и Glances (`--webserver --bind`) только к `127.0.0.1`. В `tai-lung-settings` проверить все четыре политики, включая Bluetooth без включения при загрузке, перенос тома и выключение Homepage. Не менять существующие ключи, маршруты, параметры NVIDIA, данные на дисках или поведение SOPS.

`local.prowlarr.indexers` задаёт имена индексеров Prowlarr для всего контента. Выбор FlareSolverr и поиск альбомов независимы. Первый получает ключи для сопоставления по словам только при включённом FlareSolverr. Второй раскрывает имена в порядке `local.musicFetch.albumIndexers`. Порядок приоритета не зависит от сортировки атрибутов. Общий список не создаёт индексеры и не переписывает настройки Prowlarr. Проверить неизвестный ключ, повтор и добавление индексера только для видео.

### Slade

```nix
{
  platform = "openwrt";
  profiles = [];
  modules = ["home-lan" "sanctum-dns"];
  local = {
    dnsHost = "tai-lung";
    firmwareKey = "firmware";
    adminKey = "admin";
  };
  settings = {
    networking.wan = "dhcp";
    firmware = {
      packages = ["dnsmasq" "dropbear" "firewall4" "luci" "ucert"];
      configHash = "7665d5377e6bd076f59325d0dbfc53253925c054b8564e2c75c4a2bd6c9d0072";
    };
    features = {
      wifi = { ssid = "WiFi"; country = "RU"; channel2g = 6; channel5g = 36; passwordSecret = "wifi_psk"; };
      dns.domain = "lan";
      firewall = { wanPolicy = "DROP"; forwards.tai-lung.tcp = [80 443]; };
      ssh.passwordAuthentication = false;
    };
  };
}
```

Железо Slade: `realtek / rtl8197f / xiaomi_r4_rd05`. Привязка публичных ключей выбирает существующие `packages/rd05/slade/{firmware,admin}.pub`. Имя секрета Wi-Fi остаётся ссылкой. Сохранить `lib.evalModules` с `class = "openwrt"` и те же модули схемы. Из LAN идут hostname, адреса и срок DHCP. `sanctum-dns` читает только результат Tai Lung: если nginx выключен, записей нет. Иначе взять базовый домен, домен включённого SSH-over-TLS и домены включённых сервисов с nginx vhost и доступом из LAN (`[]` или точное вхождение CIDR). Адрес назначения берётся из LAN. Обратная зависимость Tai Lung от Slade запрещена.

## Куда переносить код

| Сейчас | Владелец после переноса | Что остаётся на границе |
| --- | --- | --- |
| `hosts/_lib.nix`, пять `default.nix` | `nixos/hosts/_lib.nix`, явные экспорты платформ | `mkHost` и выбор листьев из данных; проверка состава платформ и ключей модулей |
| `hosts/*/hardware.nix`, boot, PRIME, диски и disko | `nixos/hosts/<name>/hardware.nix` и локальные `_*.nix`, `openwrt/hosts/slade/hardware.nix` | Сохранить порядок модулей, загрузчики, версии ядра, PCI/DRM, файловые системы, mount dependencies и аппаратные исключения. Пути секретов не перемещать вместе с железом. |
| `hosts/_secrets.nix` и sops в конфигурациях | `nixos/hosts/_secrets.nix` и локальные привязки | Оставить исходные зашифрованные файлы в `hosts/<name>/secrets`, владельца и формат. Путь к ключу получать от home пользователя. Restart units, LoadCredential и условие виджетов без изменений. |
| `hosts/_home-lan.nix`, `_lan-plan.nix` | данные LAN и `lib/lan-plan.nix` с явным импортом | Сохранить проверки MAC, адресов, spare и диапазонов DHCP. `packages/rd05/_home-lan.nix` и Tai Lung берут один расчёт, не импортируют машину. |
| `hosts/slade/configuration.nix`, `_profile.nix` | `openwrt/hosts/slade/`, `openwrt/features/_sanctum-dns.nix`, `packages/rd05/slade/_profile.nix` | Оставить `config/plan/profile`, overlay и имена пакетов. Передавать результат хоста в `_build.nix`, не читать `hosts/` из сборщика. |
| `nixos/base/_preferences-options.nix`, `general`, `user-environment` | пользователь рядом с `environment`, отдельная политика групп и nh, `preferences` как совместимый вход | `base/general/desktop/deploy-rs/sanctum` остаются доступными. `general` сохраняет прежний состав для внешнего импорта; хосты выбирают части отдельно. |
| `packages/environment.nix`, `packages/zsh.nix` | `packages/environment/_bundle.nix`, пакетный экспорт, `nixos/features/environment.nix` | Один список программ. Вынести `desktop` и `terminal` к их исполнителям, `nix-check-bin` в пакет. Сохранить публичные имена. |
| `desktop-session`, `zen-browser`, `appearance`, `gtk`, `apps` | выбор роли в системной интеграции, действия и рендереры в `packages/` | `zen-browser` совместим с `programs.zen-browser.package`, не решает за браузер. Системные службы, порталы, GTK/dconf, polkit, PAM, login и проверки ресурсов остаются в NixOS. |
| `packages/niri.nix`, `nixos/features/_umbriel.nix`, `_session-lock.nix` | `packages/{niri,umbriel}/`, общие `_desktop-*.nix`, адаптер блокировки | Чистые KDL/TOML, запуск и проверка обоих; таймеры, blank и lock применяются к активному композитору. |
| `packages/browsec.nix` и внешний headless | пакет GUI отдельно от `nixos/features/browsec.nix`, интеграции desktop/media | Группа, capabilities и setuid-политика только в NixOS. Не смешивать GUI с headless и не запрашивать секрет, когда функция отключена. |
| `hosts/tai-lung/{_deploy,_operator,_media,_volumes}.nix` | `nixos/hosts/tai-lung/`, общая политика доступа и локальные адаптеры | Разделить доступ, вывод узла deploy, привязки сервисов и томов. Проверки `_tai-lung-settings`, `_tai-lung`, `_media-invariants` и `media` должны использовать соответствующую реализацию вместо старого пути. |
| `nixos/features/sanctum/` | те же листья и `_service.nix`, последний блок миграции | Одна запись в `serviceNames`, прежние aliases, реестр, HTTP, тесты, сохранение состояния. |

### Шаблоны

Маленький компонент держать одним файлом. Каталог с `default.nix` нужен при наличии исходников, ассетов или нескольких тесно связанных файлов. Обычный `.nix` внутри автоимпорта экспортирует flake-parts модуль, `_*.nix` только явно импортируется. Для новой интеграции сначала найти владельца по зависимости: пригодится без NixOS, значит пакет; создаёт группу, службу или путь в `/etc`, значит системный модуль; знает две стороны, значит отдельная интеграция; знает конкретный диск, ключ или исключение, значит адаптер машины. Фикстуры только в `tests/`.

Пример экспортирующего файла пакета и его обычного помощника соответственно:

```nix
{inputs, ...}: {
  perSystem = {pkgs, ...}: {
    packages.viewer = import ./_viewer.nix {
      inherit pkgs;
      inherit (inputs.wrappers.lib) wrapPackage;
    };
  };
}
```

```nix
{pkgs, wrapPackage}:
wrapPackage {
  inherit pkgs;
  package = pkgs.bat;
  env.BAT_PAGING = "never";
}
```

Системный лист использует существующую опцию. Пример интеграции читает её итоговое значение, не задаёт вторую `enable`:

```nix
{
  flake.nixosModules.trim = {
    services.fstrim.enable = true;
  };
}
```

```nix
{self, ...}: {
  flake.nixosModules.admin-network = {config, lib, ...}: let
    account = config.preferences.user.name;
  in {
    imports = [self.nixosModules.preferences];
    config.users.users.${account}.extraGroups =
      lib.optional config.networking.networkmanager.enable "networkmanager";
  };
}
```

В реальной конфигурации одиночное `services.fstrim.enable` оставляем прямо в данных, как у Gru. Интеграция с пользователем должна сама импортировать объявление имени, если оно не upstream. Новую локальную опцию объявить прямо с реализацией: узкий тип, default только при безопасном поведении, проверка конфликтов с именами полей, тест с альтернативным значением. Не превращать каждый параметр генератора в опцию.

## Роли и потребители

Область выбора: shell и редактор принадлежат окружению пользователя, сеть и обход ограничений машине, композитор конкретной сессии. Терминал, браузер и уведомления выбираются для графических сессий машины. Список `sessions` устанавливает несколько сессий, но каждая запускает только свой композитор и один набор исполнителей. Пока потребности в различных браузерах по сессиям нет, не заводить ещё один слой переопределений. Первая сессия определяет defaultSession и команду по умолчанию, не отменяя ручного выбора в greetd/tuigreet или ly.

| Выбор | Текущие исполнители и альтернатива | Что получает потребитель |
| --- | --- | --- |
| `terminal` | Ghostty с существующей развилкой nixglhost, Foot | Исполняемый файл и argv запуска команды. `TERMINAL`, `FLAKE_TERMINAL_COMMAND`, keybind, launcher, меню и Quickshell используют один выбор. Не разбивать по пробелам. |
| `shell` | обёрнутый Zsh, штатный Bash Tai Lung | Пакет login shell, путь к binary и способ подключить дополнения; `users.users.<name>.shell` и запуск окружения. Не менять shell служб. |
| `browser` | Zen, Chromium, `null` | argv открытия URL и имя для меню. При `null` нет переменной, записи, webApps и пакета. Явное сочетание клавиш без команды ошибочно. |
| `editor` | Kakoune или Helix | Выбранная команда для `EDITOR`, редактирования командной строки и `nix-check-bin`. Остальные установленные редакторы не удалять. |
| `sessions[]` | Niri, Umbriel | Нативная конфигурация, имя сессии, команда старта, действие lock/blank и интерфейс управления окнами. Не использовать первый элемент для определения текущей сессии. |
| `notifications` | Quickshell, второй вариант для проверки: отдельный mako | Один владелец `org.freedesktop.Notifications`. Действия истории и очистки только при поддержке. Внешний исполнитель требует отключить `NotificationServer` в `Services/Notifs.qml`, его историю, IPC и зависимые кнопки. Панель, блокировка и обычная отправка через D-Bus остаются. |
| `bypass` | Browsec desktop на Gru, Browsec media на Tai Lung, выключено | Для UI: статус, управление и маршруты через адаптер `Browsec*.qml`. Для медиа: proxy URL, исключения, изоляция, готовность и зависимости юнитов. Не считать GUI с capabilities заменой headless. |
| `mesh` | Tailscale, выключено; иной backend только с явными адресами и маршрутом | Вычисленные интерфейс, доверенные префиксы обеих семей и доступность узла; потребители: firewall, SSH, Git, Pecunia, deploy и Sanctum. Подключение WG клиента не даёт доверия само по себе. |

Для проверки заменяемости сетевых ролей использовать отдельные тестовые адаптеры с другими значениями, не подменять входы flake. При отключении mesh убрать его CIDR, trusted interface и привязанный порт Pecunia; правило только для mesh закрыть, не преобразовывать в `allowedNetworks = []`. При отключении обхода не отправлять защищённый трафик напрямую: отключить зависящие службы или отклонить противоречивый запрос. Отсутствие интеграции не должно тянуть чужой пакет, службу, таймер или секрет. Это не обещание вычислять весь flake без закрытых inputs.

### Сеть между машинами

Действующему исполнителю нужны четыре конкретные возможности. Сетевой модуль предоставляет активный интерфейс, префиксы и адрес узла. Две специальные функции принадлежат адаптеру исполнителя: как определить прямой путь и как открыть частный HTTPS. Код этих функций не попадает в данные хоста.

| Потребитель | Вход и поведение при отсутствии возможности |
| --- | --- |
| Firewall, OpenSSH, Git и веб-сервисы | Получают интерфейс и список префиксов из итогового состояния. В `sanctum/git` заменить проверку Tailscale и жёсткие CIDR на эти значения. Пустой доступ Git даёт `DenyUsers`, не открытый вход. При импорте старого standalone без выбора роли сохранить совместимый Tailscale-адаптер. |
| Pecunia | Сервис предоставляет только локальный endpoint. При выбранном `pecuniaMeshPort` адаптер частного HTTPS владеет юнитом публикации и зависимостями: сейчас `tailscale serve`, `tailscaled.service` и `pecunia-api.service`. Для включённой сети без такой возможности требование порта отклоняется. При выключенной сети нет порта и юнита, API не выставляется наружу. Сохранить standalone-контракт `api.tailnetPort`. |
| deploy-rs | Адрес для OpenSSH выводит адаптер узла. `tools/deploy_route.py` получает способ поиска прямого IPv4 от выбранного исполнителя, сейчас `tailscale ping`. Локальность адреса по-прежнему проверяет общий код. Без подтверждения не включать fastConnection; `--lan` без подходящего адреса завершать ошибкой. При полном отсутствии сети не переходить автоматически на публичный SSH. Явные `--lan IP` и `--ssh` не смешивать. Не менять sshOpts, аутентификацию и откат. |

Проверка замены: тестовый модуль с другим интерфейсом, IPv4/IPv6, именем узла и без автообнаружения, с отдельной тестовой публикацией HTTPS и без неё. Сверить итоговые ACL, SSH Match, firewall, юниты и выбор маршрута без сетевых обращений. В результате не должно быть старых CIDR, вызовов Tailscale и зависимостей от tailscaled. Проверить и полностью отключённый вариант. Общую часть проверить на шаге 13, deploy на 17, Git и Pecunia только при переносе Sanctum на 25. Обновить [руководство Tai Lung](../hosts/tai-lung/README.md) и [политику доступа](../nixos/README.md#tai-lung-deployment-access) вместе с любым изменением интерфейса маршрутов.

`profiles/home-lan.nix` задаёт одну LAN. У Tailscale один владелец `100.64.0.0/10` и `fd7a:115c:a1e0::/48`. Разделить источники deploy и политику веб-сервисов: `private` у Tai Lung сейчас означает LAN `192.168.31.0/24` и включённую mesh; `public` разрешает пустой ACL только перечисленным сервисам, не включает сервис. `gitFrom` ограничивает Git, `musicFrom` даёт только gateway /32. Отдельно сохранить IPv4 default standalone Updaterr, loopback-default реестра и RFC1918 для split routing. Не превращать диапазон маршрутизации в ACL. Проверить смену подсети, шлюза, интерфейса и отсутствие mesh на всех потребителях.

### Тема, клавиши и редакторы

Перенести исходные 16 цветов из `theme.nix` в `profiles/theme.nix`. Оставить `theme.nix` явной точкой экспорта `theme` и `themeNoHash` с прежними ключами и форматом. Один чистый помощник даёт имена фона, текста, выделения, ошибки, акцента, ANSI и преобразования hex/RGB. Общие имена шрифтов (Ubuntu Sans, JetBrainsMono Nerd Font), курсора DMZ-Black/24, иконок и GTK задавать данными, сопоставлять с пакетами только в реализации. Не передавать расширенный объект в старый `mapAttrs stripHash`.

Сначала сравнить итоговые байты без смены палитры. Затем отдельным шагом согласовать отличающиеся цвета Ghostty, Kakoune, Helix, bat, fzf, prompt, Zsh, Quickshell и декораций сессий. Не подменять автоматически пакеты GTK и иконок, не перекрашивать контент и статусные цвета без проверки контраста. Проверка: один изменённый цвет в тестовой палитре доходит до каждого формата; GTK 3/4, dconf, XCursor и Quickshell видят одинаковые имена ресурсов. Проверить QML и существование файлов в пакетах.

`packages/_desktop-keys.nix` уже знает общие команды, пары нативных операций, конфликты и рабочие пространства. Оставить один список логических действий с клавишами, подписями и доступностью. `_desktop-actions.nix` разрешает argv и меню, KDL и TOML переводят только нативные действия. Горячая клавиша, меню, fallback which-key и IPC используют те же argv. Сохранить w0..w9, раскладки us,ru, caps:escape, Super, повтор 40/250, Discord и YouTube Music, обе раскладки меню. Проверять коллизии после нормализации модификаторов и Wheel, отсутствие приложения, явные исключения конкретного композитора, несколько привязок и `[]` для отключения. Клавиши редактирования в терминале и shell не подмешивать в глобальные.

Панель не должна опрашивать Niri из Umbriel. Выбор IPC скрыт за `Services/Compositor.qml`; интеграции узнают текущую сессию из запуска, а не из списка установленных. Проверить два порядка входа, запуск только одного watcher, idle 300/600, блокировку, clipboard и восстановление после смены сессии. У Niri оставить GPU, kanshi и специфические binds в его адаптере. У Umbriel оставить рабочий TOML, `start-umbriel` и VM, не ограничиваться успешным eval.

`umbriel-session-vm` запускает композитор напрямую. Добавить отдельную `desktop-login-vm`: загрузиться до greeter, войти через штатный пункт по умолчанию, проверить исполняемый файл и переменные **активной** сессии, выйти, через greeter вручную выбрать вторую. Повторить в обратном порядке. Проверить реальный запуск `niri-session` и `start-umbriel`, ровно один актуальный Quickshell, владельца службы уведомлений, отсутствие старых IPC-сокетов, процессов idle и watcher, переменных старой сессии в systemd пользователя. Не заменять этот сценарий проверкой KDL/TOML.

В `packages/_editor-settings.nix` вынести только совпадающие намерения: семантические цвета, выбор LSP/форматтера для совпадающих языков (проверить nixd и Alejandra), действия открыть, сохранить, выйти. Параметры, которые различаются сейчас, остаются в адаптерах: относительные номера Helix, подсветка строки и правила отступов Kakoune, курсоры, плагины, jj gutter и clipboard. Не навязывать одному редактору модель другого. Тестировать вызов через rex-tui, не только конфиг.

### Один environment, два выхода

`packages/environment/_bundle.nix` получает `pkgs`, выбранные обёртки и данные ролей. Внутри один упорядоченный список `tools`, из него строятся PATH и дополнения. Зависимости направлены так: программы → дополнения → shell → bundle. Не включать shell, bundle или агрегат дополнений в их собственные входы. Программы, которым нужен бинарник shell, получают базовый интерпретатор, не bundle.

1. `packages.<system>.environment` сохраняет запускаемый обёрнутый Zsh со всеми текущими инструментами (в том числе Pi и Rex), man pager и именем команды. `packages.zsh`, `completions` и `shell-completions` остаются доступны. Пакету не нужен пользователь NixOS.
2. `nixosModules.environment` назначает ровно этот пакет выбранному пользователю для того же набора ролей. Публичный `user-environment` остаётся агрегатом из `environment`, политики nh и совместимых входов; не создавать между ними циклический импорт. Для нестандартного выбора вызывает тот же конструктор, не копирует `tools` в `environment.systemPackages`. Контракт: одинаковые `drvPath` при одинаковом выборе, бинарники, PATH и дополнения. Создание пользователя отделено от wheel, nh clean и WSL. При замене shell инструменты bundle должны сохраниться; отдельное отсутствие bundle на сервере явно выбрано.

| Область | Переменные и поведение |
| --- | --- |
| Пользовательский bundle | `EDITOR`, `MANPAGER`, `MANROFFOPT`, PATH инструментов; уважать явный выбор пользователя и проект. Проверить `SHELL` при login, `nix run` и вложенном запуске: не подменять настоящий login shell значением `BASH_SOURCE` вспомогательной обёртки. |
| Interactive shell | `FZF_DEFAULT_OPTS`, `FZF_CTRL_T_*`, история, fpath, devenv hook, aliases, completion и ZLE. Оставить минимальный неинтерактивный запуск, без виджетов и записи истории. Проверять порядок поиска ниже, без накопления путей. |
| Сеанс графики | `TERMINAL`, `FLAKE_TERMINAL_COMMAND`, `BROWSER` при наличии, `GTK_THEME` и `XCURSOR_*`. Проверить, что не попадают в WSL, системные службы и другие сессии через общий user manager. |
| Одна программа и её потомки | `NH_FLAKE`, `JJUI_CONFIG_DIR`, локальные конфиги редакторов, `QS_*`, `QML_XHR_ALLOW_FILE_READ`, настройки GL. `PROXY_URL`, `HTTPS_PROXY` и `NO_PROXY` только нужным юнитам. Не задавать их глобально из shell. |
| VCS | Убрать системное принуждение `GIT_AUTHOR_NAME`, `GIT_COMMITTER_NAME`, `JJ_USER`. Прежнее полное имя остаётся слабым default в Git и jj. Не вводить email, не менять явные значения автора/коммитера. |

Для обычных команд порядок поиска от старшего к младшему: активный проект, `$HOME/.local/bin`, инструменты bundle, унаследованный PATH. Вне проекта его слой отсутствует. Явно вызываемые внутренние зависимости плагинов не должны перехватывать одноимённые команды пользователя. Проверить прежде всего `devenv` и `sqlite`, которые сейчас добавляются ещё раз в extraRC. Дополнения выбираются по фактической команде.

В каждом из трёх состояний (до входа в проект, внутри, после выхода) проверить `command -v`, путь реального исполняемого файла, значения и происхождение настроек Git и jj. Включить сценарий с собственным jj проекта, как в `devenv.nix`. Системный или проектный бинарник без обёртки не должен наследовать её конфигурационные переменные. Для обёртки отдельно проверять все уровни, включая вызов по абсолютному пути внутри проекта. После выхода восстановить предыдущий выбор без ручной очистки кеша.

### Сначала воспроизвести ошибки

Для каждого из трёх исправлений отдельно добавить проверку в `tests/packages/`. Выполнить `devenv shell flake-test NAME` до правки, убедиться, что упал именно ожидаемый assert. Сохранить причину и результат, затем исправить в том же малом change, повторить сборку проверки, показать и остановиться. Если проверка уже проходит, сначала уточнить воспроизведение. Только временные HOME, XDG и репозитории в sandbox, без личных файлов, сетевых запросов и записи при старте.

* `vcs-config-precedence`. В закреплённой библиотеке Git выставляет `GIT_CONFIG_GLOBAL`, jj выставляет `JJ_CONFIG`. Приоритет снизу вверх: обёртка, личные файлы в нативном порядке, repo, Git worktree (`extensions.worktreeConfig`) или jj workspace. Проверить конфликтующий и неперекрытый ключ, имя автора, оба расположения личного файла, include, переменные вызывающего процесса, два worktree/workspace, стандартные команды записи и запуск вне репо. Смотреть происхождение через `git config --show-origin --show-scope` и `jj config list --include-overridden`. Не использовать `-c`, `--config` или глобальный экспорт identity как defaults. Для Git проверить слабый слой system с сохранением существующего системного файла, `GIT_CONFIG_NOSYSTEM` и заданного пользователем пути, не подменять global. Для jj проверить упорядоченные пути defaults и штатных пользовательских источников, включая каталог конфигов; убедиться, что `config set --user` не пишет в store и не меняет место назначения. Если библиотека не умеет сохранить эти условия, заменить только её привязку конфига к процессу, не писать файлы в HOME. Проверить также вызовы из jjui и оболочки.
* `environment-completions`. Сейчас объединяется только `share/zsh/site-functions`, хотя проектный hook знает ещё vendor-completions. Составить список команд из фактических `bin/` всех инструментов и обёрток, включая подкоманды и алиасы. Для каждой команды: сохранить штатные файлы исходного пакета через обёртку, иначе использовать поддерживаемый генератор, иначе локальный адаптер рядом с программой. Явно перечислить программы без интерфейса дополнений и их проверяемый fallback, не считать пустой файл поддержкой. Проверить конфликты имён, `_codex`, `_claude`, Git, jj, nh, Pi, Rex и остальные по полному списку: регистрация в `_comps` и реальные кандидаты на Tab в PTY. Войти в проект, перекрыть команду, выйти, проверить кеш функций и удаление старых кандидатов, повторить без дублей. Не запускать все CLI на каждом старте.
* `shell-scope`. Снять только интересующие тестовые значения в чистом процессе, login, interactive, `zsh -c`, вложенной shell, проекте, графической сессии и дочерней программе. Проверить сохранение внешних значений, видимость и отсутствие переменных из таблицы, PATH/fpath после двух входов и выхода, Ctrl-R, Ctrl-X Ctrl-E и сохранность истории. Для NixOS проверять также итоговые `environment.variables`, `sessionVariables` и окружение конкретного юнита. Тестировать обе формы environment.

## Словарь существующих опций

Срез базовой ревизии по четырём вычисленным `options`: пройти `preferences`, `features`, `custom-hardware`, `desktop-session`, `user-environment` и `sanctum` до `_type = "option"`, объединить пути по имени. Хост назначает опцию, если в `option.files` есть определение из `hosts/`, включая `_*.nix` и производные настройки. Это не число ручных решений и не статистика использования. Из 219 путей 107 назначаются, 112 нет. Границу подсчёта проводить до подмодулей и динамических имён. Отдельно ниже перечислены не попавшие в срез публичные входы. Переснять список после каждого переноса: после переезда в адаптер одна лишь проверка пути `hosts/` уже недостаточна.

### Без определений из hosts: 112

Для удаления нужно доказать отсутствие потребителя, проверить alternate/disabled и явно показать исчезнувшие пути. Поддерживаемые внешние входы, тестируемые варианты и внутренние каналы не считать неиспользуемыми. Если совместимость требует старого пути, оставить alias с единственным владельцем, согласовать его удаление отдельно. Из 112 путей 70 относятся к Sanctum: не ломать контракт сервисов ради сокращения числа опций.

До реорганизации собрать фикстуру внешнего пользователя `module-compatibility` по [публичным настройкам](../nixos/README.md) и [примерам](../README.md#package-map). Проверить не только доступность пути, но и конечные группы, пакет nh, shell, команды автозапуска, клавиши, присвоение пакетов, путь к процессу и отсутствие эффекта при отключении. Повторить на каждом переносе. Для `extraGroups` нужен адаптер, а не alias на динамическое имя пользователя. Удаление этих входов не входит в шаг 23.

| Пути на базе | Решение |
| --- | --- |
| `custom-hardware.intelgpu.driver`, `custom-hardware.intelgpu.loadInInitrd`, `custom-hardware.intelgpu.vaapiDriver`, `custom-hardware.intelgpu.enableHybridCodec` | Оставить в самостоятельном intel. По умолчанию i915 в initrd, оба VAAPI и hybrid=false. В module-compatibility проверить xe и ограничение версии ядра, выключенный initrd, выбор одного VAAPI и hybrid для старого драйвера, включая 32-битные пакеты. |
| `desktop-session.compositors`, `desktop-session.loginManager` | Сохранить порядок и выбор greetd/ly в desktop-session. В данных источник списка только sessions. |
| `desktop-session.terminalPackage`, `desktop-session.terminalExecArgs`, `desktop-session.browserPackage`, `desktop-session.quickshellPackage` | Сохранить как входы заменяемых компонентов и совместимые точки настройки; аргументы запуска принадлежат исполнителю. Не создавать второй выбор пакета в профиле. |
| `desktop-session.audioPackage`, `desktop-session.webApps` | Оставить в интеграции меню: отключение звука, подмена приложений и URL проверяются в gru-desktop. |
| `desktop-session.cursor`, `desktop-session.gtkTheme.name`, `desktop-session.gtkTheme.package`, `desktop-session.icons.name`, `desktop-session.icons.package` | Перенести общие значения в тему, сохранить совместимые подмены ресурсов в appearance/gtk и проверки каталогов. |
| `desktop-session.keyboard`, `desktop-session.shortcuts` | Оставить одну схему ввода и действий в _desktop-settings и _desktop-keys, обе сессии проверяются на альтернативных значениях. |
| `desktop-session.idle.lockAfter`, `desktop-session.idle.blankAfter` | Оставить рядом с idle, проверять положительные интервалы и blank > lock. Не заводить копии на композитор. |
| `features.apps.packages.localsend`, `features.apps.packages.mpv`, `features.apps.packages.obs-studio`, `features.apps.packages.telegram`, `features.apps.packages.vscode` | Оставить nullable-слоты apps: выключение и замена проверяются; передавать только нужные команды, не весь набор. |
| `features.deploy-rs.initiator.package`, `features.rex-session.package` | Сохранить оба входа у модулей. Их читают gru-browsec и tai-lung. Проверить установку альтернативного deploy-rs и путь ExecStart альтернативного Rex. |
| `features.deploy-rs.server.passwordlessSudo` | Оставить false и запрет на Tai Lung: на опцию завязана проверка привилегий. Не создавать признак в профиле. |
| `features.display-mirror.extendedPosition`, `features.display-mirror.internalOutput` | Оставить у display-mirror с defaults 1920,0 и eDP-1. В module-compatibility проверить другой выход и позицию в сгенерированных правилах kanshi и команде зеркалирования. |
| `features.display-mirror.shortcut` | Перенести Mod+P в общий список действий. Сохранить возможность выключить, проверку коллизий и совместимость входа при переходе. |
| `features.solaar.user` | Оставить у Solaar. Default берётся из имени основного пользователя. В module-compatibility проверить другого объявленного пользователя в ConditionUser обоих юнитов, udev и отказ для неизвестного аккаунта. |
| `features.vm.bridgeName`, `features.vm.storagePool` | Сохранить в vm: альтернативные значения в enabled-тесте проходят до preseed и firewall. |
| `preferences.autostart` | Сохранить документированный вход как alias общих команд запуска. В оба рендерера передавать аргументом. |
| `preferences.niri.autostart`, `preferences.niri.binds` | Не мёртвые: пишет display-mirror. Оставить входы у адаптера Niri, убрать из общих предпочтений с сохранением переходного alias. |
| `preferences.user.fullname` | На шаге 18 передать значение в defaults Git/jj. Сохранить путь как совместимый вход и проверить, что личное имя имеет приоритет. |
| `user-environment.extraGroups` | Сохранить совместимый вход в user-environment. Он добавляет группы только выбранному пользователю. Проверить пустой список, дополнительную группу и состав general. |
| `user-environment.nhPackage` | Совместимый alias к programs.nh.package с нынешним default при импорте user-environment. Проверить переопределение старым и новым путями по отдельности. |
| `user-environment.shellPackage` | Оставить вход выбора shell у environment, для прежнего пути один совместимый alias. |
| `sanctum.credentialDirectory`, `sanctum.generatedCredentials`, `sanctum.reservedDomains` | Сохранить внутренние каналы генератора и проверки уникальности. Не делать данными хоста. |
| `sanctum.cockpit.domain`, `sanctum.cockpit.port`, `sanctum.feishin.domain`, `sanctum.feishin.port`, `sanctum.homepage.domain`, `sanctum.homepage.port`, `sanctum.microbin.domain`, `sanctum.microbin.port`, `sanctum.navidrome.domain`, `sanctum.navidrome.port`, `sanctum.skinem.domain`, `sanctum.ttyd.domain`, `sanctum.updaterr.domain`, `sanctum.updaterr.port`, `sanctum.vaultwarden.domain`, `sanctum.vaultwarden.port` | Сохранить пути к записи реестра, а не отдельные defaults. Проверять смену домена и порта на proxy, URL и клиентах. |
| `sanctum.croc.port`, `sanctum.jellystat.port`, `sanctum.pecunia.port`, `sanctum.pecunia.api.port`, `sanctum.skinem.gatewayPort`, `sanctum.skinem.grpcPort`, `sanctum.skinem.healthPort`, `sanctum.skinem.webhookPort` | Оставить контракт слушателей, прокси и проверок портов у сервисов. |
| `sanctum.nginx.httpPort`, `sanctum.nginx.httpsPort`, `sanctum.nginx.sshOverTls.domain`, `sanctum.nginx.sshOverTls.internalPorts.https`, `sanctum.nginx.sshOverTls.internalPorts.ssh`, `sanctum.nginx.sshOverTls.internalPorts.sshTls`, `sanctum.nginx.sshOverTls.plainSsh`, `sanctum.nginx.sshOverTls.sshPort` | Сохранить контракт диспетчера, внутренних слушателей и deploy. Проверить другой порт, отключение, plain SSH и DNS Slade. |
| `sanctum.homepage.misc`, `sanctum.microbin.maxUploadMiB`, `sanctum.skinem.homepage.enable`, `sanctum.skinem.localDatabase`, `sanctum.ttyd.user`, `sanctum.ttyd.username` | Сохранить сервисные API, варианты виджета, лимита, БД и разделения системного пользователя и login. Не дублировать в хосте. |
| `sanctum.jellystat.package` | Сохранить точку замены пакета сервиса на границе с upstream, не добавлять в профиль. |
| `sanctum.updaterr.mediaDir`, `sanctum.updaterr.qbitPort`, `sanctum.updaterr.radarr.dataDir`, `sanctum.updaterr.radarr.port`, `sanctum.updaterr.sonarr.dataDir`, `sanctum.updaterr.sonarr.port` | Сохранить standalone-входы. При интеграции выводить из итоговых media и приложений, сверить альтернативные каталоги и порты. |
| `sanctum.media.backup.schedule`, `sanctum.media.beets.schedule`, `sanctum.media.report.schedule`, `sanctum.media.report.telegram`, `sanctum.media.yandexMusic.schedule` | Сохранить расписания и канал отчётов у владельцев таймеров. Проверить disabled и отсутствие credentials. |
| `sanctum.media.preferences.videoProfiles`, `sanctum.media.resumeStorage`, `sanctum.media.stateDir`, `sanctum.media.subvolume`, `sanctum.media.trackfs.folder` | Сохранить: профили Recyclarr и обратная совместимость пути, хранилища и существующего состояния. Не мигрировать данные. |
| `sanctum.media.musicFetch.maxLikesAgeHours`, `sanctum.media.musicFetch.minAlbumTracks`, `sanctum.media.musicFetch.peerPort`, `sanctum.media.musicFetch.qbittorrentPort`, `sanctum.media.musicFetch.soulseekPeerPort`, `sanctum.media.musicFetch.soulseekPort`, `sanctum.media.musicFetch.search.album.maxMiB`, `sanctum.media.musicFetch.search.album.perRun`, `sanctum.media.musicFetch.search.album.total`, `sanctum.media.musicFetch.search.song.maxMiB`, `sanctum.media.musicFetch.search.song.perRun`, `sanctum.media.musicFetch.search.song.total` | Сохранить контракт загрузчиков, лимиты и порты у musicFetch; проверять передачу обоим процессам и отсутствие при выключении. |

### С определениями из hosts: 107

Все пути `sanctum.*` в этом разделе относятся к Tai Lung. Передавать статические значения напрямую, вычисляемые определения оставить в интеграциях. Названия путей здесь исходные.

| Пути на базе | Решение |
| --- | --- |
| `preferences.hostname` | У всех четырёх источник имени каталог. Сохранить alias к networking.hostName. |
| `preferences.user.name` | Tai Lung задаёт server, рабочие машины получают ds2 из personal. Пользователь владеет именем, интеграции его читают. |
| `features.display-mirror.enable`, `preferences.niri.renderDrmDevice` | Gru: аппаратный факт в железе, условие включения рядом с интеграцией Niri. |
| `features.apps.enable`, `features.solaar.enable`, `features.solaar.rules`, `features.wireguard.interfaces` | Gru: включения и факты явные, YAML и привязка secret у адаптеров. |
| `features.vm.adminUser` | Aku: из имени основного пользователя и явного разрешения. |
| `features.deploy-rs.initiator.enable` | Gru и Aku: оставить в листе инициатора. |
| `features.deploy-rs.server.authorizedKeys`, `features.deploy-rs.server.enable`, `features.deploy-rs.server.lanNetworks`, `features.deploy-rs.server.user`, `features.rex-session.enable`, `features.rex-session.user` | Tai Lung: ключи и LAN из политики доступа, enable и deploy-пользователь из адаптера, rex-пользователь из admin. |
| `sanctum.cockpit.allowedNetworks`, `sanctum.feishin.allowedNetworks`, `sanctum.homepage.allowedNetworks`, `sanctum.media.musicFetch.allowedNetworks`, `sanctum.microbin.allowedNetworks`, `sanctum.navidrome.allowedNetworks`, `sanctum.skinem.allowedNetworks`, `sanctum.ttyd.allowedNetworks`, `sanctum.updaterr.allowedNetworks`, `sanctum.vaultwarden.allowedNetworks` | Политика доступа машины. Для musicFetch только шлюз. Не менять default standalone. |
| `sanctum.services`, `sanctum.tcpPorts`, `sanctum.terminalUser` | Реестр, порты Minecraft и ограниченный operator формирует интеграция. |
| `sanctum.feishin.enable`, `sanctum.jellystat.enable`, `sanctum.navidrome.enable`, `sanctum.homepage.networkInterface`, `sanctum.homepage.overview.mediaDisk`, `sanctum.homepage.title`, `sanctum.updaterr.enable`, `sanctum.updaterr.encryptedLogin` | Сохранить производные определения: тома, условное включение, пользователь, доступ и интеграция приложений. |
| `sanctum.git.authorizedKeys`, `sanctum.pecunia.api.tailnetPort`, `sanctum.pecunia.api.tokenSecret`, `sanctum.pecunia.bot.ownerSecret`, `sanctum.pecunia.bot.tokenSecret`, `sanctum.skinem.environment`, `sanctum.skinem.secrets` | Разрешённые назначения ключей, привязки SOPS, производные URL и вход из mesh. |
| `sanctum.media.backup.enable`, `sanctum.media.beets.enable`, `sanctum.media.configureApplications`, `sanctum.media.enable`, `sanctum.media.gids`, `sanctum.media.report.enable`, `sanctum.media.trackfs.enable`, `sanctum.media.trackfs.mappedAlbums`, `sanctum.media.uids`, `sanctum.media.unpackerr.enable`, `sanctum.media.yandexMusic.enable` | Явные настройки медиа в данных Tai Lung. Декларации и проверки остаются в media. |
| `sanctum.displayName`, `sanctum.domain`, `sanctum.git.repositories`, `sanctum.homepage.overview.mediaWidgets`, `sanctum.homepage.temperatureSensor`, `sanctum.nginx.acmeEmail`, `sanctum.updaterr.addGoblinTrack`, `sanctum.updaterr.autoDownload`, `sanctum.updaterr.maxEpisodeGiB`, `sanctum.updaterr.maxMovieGiB`, `sanctum.updaterr.minSeeders` | Прямые значения Tai Lung для сервисов, не менять типы или имена. |
| `sanctum.cockpit.enable`, `sanctum.croc.enable`, `sanctum.git.enable`, `sanctum.homepage.enable`, `sanctum.homepage.overview.enable`, `sanctum.microbin.enable`, `sanctum.nginx.enable`, `sanctum.nginx.sshOverTls.enable`, `sanctum.pecunia.api.enable`, `sanctum.pecunia.bot.enable`, `sanctum.pecunia.enable`, `sanctum.scrutiny.enable`, `sanctum.skinem.enable`, `sanctum.ttyd.enable`, `sanctum.uptime-kuma.enable`, `sanctum.vaultwarden.enable` | Выбор сервисов остаётся в данных. Не генерировать enable из ACL или наличия настроек. |
| `sanctum.media.musicFetch.albumUid`, `sanctum.media.musicFetch.maxAlbums`, `sanctum.media.musicFetch.maxTracks`, `sanctum.media.musicFetch.reserveGiB`, `sanctum.media.musicFetch.soulUid`, `sanctum.media.preferences.applications`, `sanctum.media.preferences.extraVideoLibraries`, `sanctum.media.recyclarr.enable`, `sanctum.media.recyclarr.instancePrefix`, `sanctum.media.recyclarr.profileName`, `sanctum.media.recyclarr.profiles.radarr`, `sanctum.media.recyclarr.profiles.sonarr` | Явные настройки поиска и профилей на машине, не вычислять повторно в других модулях. |
| `sanctum.media.backup.mountPoint`, `sanctum.media.inaccessiblePaths`, `sanctum.media.jellyfinAdmin`, `sanctum.media.jellyfinAlias`, `sanctum.media.mediaDir`, `sanctum.media.musicFetch.enable`, `sanctum.media.musicFetch.indexers`, `sanctum.media.preferences.flareSolverrIndexers`, `sanctum.media.requiredPaths`, `sanctum.media.yandexMusic.user`, `sanctum.media.browsec.enable`, `sanctum.media.browsec.noProxy`, `sanctum.media.browsec.operators` | Тома, учётные записи, индексаторы и зависимости обхода вычисляют адаптеры media. |

### Вне шести веток

* Не подключённый к рабочим системам `nixosModules.browsec`: `programs.browsec.users` (список разрешённых пользователей) и `programs.browsec.package` (пакет с helper) не задаёт ни один хост. Сохранить публичный standalone и тест включения с другим пользователем, пустой список не выдаёт прав. `programs.zen-browser.package` тоже не назначен хостом, оставить как проверяемый alias браузера. `features.deploy-rs.server.lanNetworks` объявлена в хостовом `_deploy.nix`, уже учтена выше, перенести с владельцем доступа.
* В `features.wireguard.interfaces.<name>` хост задаёт `envSecret`. `id` и `autoconnect` не задаёт, оставить в подмодуле профиля для различающихся подключений и отрицательных тестов. `keyboard.{modifier,layout,options,repeatRate,repeatDelay}`, `cursor.{name,package,size}`, `webApps[].{key,ru,desc,url}` и отдельные `shortcuts.<action>` получают решение родительского поля. Оставить типы и проверки URL, повторов и клавиш.
* `sanctum.services.<name>`: `enable/domain/port/description/reverseProxy`, `allowedNetworks` и `homepage.{enable,siteMonitor,widget,category,name,icon,description}` остаются схемой реестра. Хост напрямую меняет сетевой доступ, остальные значения поставляют сервисы или defaults; `url` только для чтения. Не порождать опцию на экземпляр. `_service.nix` сохраняет перенаправление domain, allowedNetworks и при наличии port только для включённого сервиса.
* У OpenWrt хостовые модули задают `hardware.{target,subtarget,device}`, `networking.{hostName,lan,wan}`, `firmware.{packages,publicKey,configHash}`, `features.wifi.{ssid,country,channel2g,channel5g,passwordSecret}`, `features.dhcp.leaseHours`, `features.dns.{domain,overrides}`, `features.firewall.{wanPolicy,forwards}` с `<destination>.tcp` и `features.ssh.{authorizedKey,passwordAuthentication}`. Не заданная `firmware.extraPackages` вычисляется только для чтения, нужна исходникам и defconfig. Сохранить все 22 пути верхнего уровня схемы, ограничения каналов, обязательных пакетов, DROP, назначения и портов.
* `wrappersModules.niri`: `terminal`, `terminalExecArgs`, `quickshell`, `browserPackage`, `telegramPackage`, `audioPackage`, `webApps`, `keyboard`, `cursor`, `shortcuts`, `autostart`, `extraBinds`, `renderDrmDevice` остаются параметрами рендерера и совместимыми входами. `wrappersModules.{jjui,which-key}.settings` остаются форматами приложений. Это не NixOS-опции хоста. `parts.nix` объявляет типы выходов `openwrtModules`, `openwrtConfigurations` и `wrappersModules`, не превращать их в выбор пользователя. Схемы из inputs и upstream не удалять.

### Последний перенос: Sanctum

Сохранить `sanctum-core`, `sanctum-media` и `sanctum-media-browsec` как отдельные расширения. Сервисы из `serviceNames` регистрировать один раз, не создавать второй список реализаций у Tai Lung. Прежние `enable`, типы, значения по умолчанию, standalone, enabled и выключение в агрегате остаются контрактом. Проверять домены без учёта регистра и конечной точки, совпадение портов с другими слушателями, nginx, URL, Homepage и DNS Slade при изменении одного значения. В частности, прокси без порта запрещён, собственный vhost допускается.

В адаптере Tai Lung сохранить зависимость Jellystat, Navidrome, Updaterr, FlareSolverr и media-bypass от media, Feishin от Navidrome, musicFetch от media, bypass и Yandex Music. Использовать итоговые значения, включая пользовательское отключение. Сохранить список томов `/srv`, маркер готовности, недоступные пути, UID/GID, resumeStorage, conditional widgets, адреса skinem и ACME `--ari-disable`. Не включать запись настроек приложений вместо `configureApplications = false`. Для отключённого сервиса проверить удаление его прокси, таймера, зависимостей и секретов. Тесты состояния: пустой, существующий, повторный и прерванный запуск на фикстуре. Не мигрировать живые данные.

## Эталоны и прототип

До правок на базе получен snapshot `/nix/store/5xrwkm93dciaz98ivy6vc52a5qfgxirb-flake-dev-source`, Nix 2.34.9, настоящие locked inputs. Четыре пути `system.build.toplevel.drvPath`, затем `packages.x86_64-linux` и две проверки. Идентификаторы ниже обозначают **всю строку** путей для таблицы шагов.

| ID | Выход | База B0 |
| --- | --- | --- |
| 1 | `aku` | `/nix/store/d0rq9k8davhrvrkyjz9scsdzlkdf0pjr-nixos-system-aku-27.05.20261129.e713fda.drv` |
| 2 | `gru` | `/nix/store/jh0h4hgnpj60j96lg2bpapxsnskl41kb-nixos-system-gru-27.05.20261129.e713fda.drv` |
| 3 | `lich` | `/nix/store/jl3p7p8w9191jq87rfb27wxc900myq28-nixos-system-lich-27.05.20261129.e713fda.drv` |
| 4 | `tai-lung` | `/nix/store/s8nqwgsnm8cy1kx1k6fawq6p2x1kkqil-nixos-system-tai-lung-27.05.20261129.e713fda.drv` |
| 5 | `environment` | `/nix/store/n4w6p3zn7yb8237ag8rzq8plrqkgw3p7-zsh.drv` |
| 6 | `rd05-slade` | `/nix/store/s7asjlf27drka4ng1k7sin5kd4yykgcf-rd05-lab.drv` |
| 7 | `desktop` | `/nix/store/glryyr6vms7wr3c2wjg0dpsa76345mhf-niri-26.04.drv` |
| 8 | `niri` | `/nix/store/ns985151bw6j3kil17m5mc3c06n2i064-niri-26.04.drv` |
| 9 | `rd05-home-lan` | `/nix/store/wy9vyfcyr1rd9xbfrd9j7dmnklyhyh76-rd05-home-lan.drv` |
| 10 | `shell-completions` | `/nix/store/qgpryn6fcjkgiv8jxfryb44c1z4gpbb9-shell-completions.drv` |
| 11 | `slade-deploy-test` | `/nix/store/biwkkwrk4d63997vzf7mcj5hw05j4dhf-slade-deploy-test.drv` |
| 12 | `slade-firmware` | `/nix/store/9aqljbknkdmn8bd9gxp43lar4hwr9yf7-rd05-world.drv` |
| 13 | `slade-prepare` | `/nix/store/ij9axfira8i71mivr1qzkrv5z5fwcpk6-rd05-prepare.drv` |
| 14 | `terminal` | `/nix/store/ybxl3w1cp77wphaf4virpp6h01n9vwbf-ghostty-nixglhost.drv` |
| 15 | `zsh` | `/nix/store/iwccqgjdpiwx0m693nli8vax3lbwpmbi-zsh.drv` |
| 16 | `checks.openwrt-slade` | `/nix/store/iaan3hcvcby22pzaplb12ivh68nnkm9f-openwrt-slade-check.drv` |
| 17 | `checks.gru-desktop` | `/nix/store/m3xbq58ph9b81l2z0cj6kinndfd9wy66-gru-desktop.drv` |

B0.18: SHA-256 `builtins.toJSON { inherit (s) plan profile; }` для `s = openwrtConfigurations.slade`: `f89466bbf42d2f25129915bdeacf81776185d9d757ab45867e2fdc6b80213c7d`. Дополнительно пересчитан B0.19 из исходного snapshot: SHA-256 нормализованного `config` равен `e61ee0862461c6a11bf51358c0cde709681a6351374a042a9124733056431d3e`. В двух полях с публичными ключами вместо зависящих от snapshot путей сравниваем содержимое по SHA-256. Отдельно проверять назначения ключей.

B0.20: полный перечень экспортов, включая то, чего нет в каталоге (например, `theme`, `themeNoHash`, `mkWhichKeyExe` и formatter). На базе 61 пакет, 131 проверка, 57 модулей NixOS. SHA-256 JSON с завершающим переводом строки: `f30dad0ca7d64c0f184424f1b0b0384d0e5add8fa142010366fe3650879430a2`. Для диагностики сравнивать имена, а не только количество. Каталог остаётся отдельной проверкой активных сервисов.

Воспроизведение из корня без сборки и изменения lock:

```bash
set -euo pipefail
export FLAKE_DEV_ROOT=$PWD
src=$(taskset -c 2-15,18-31 nix eval --impure --raw \
  --expr '(import ./tools/_sources.nix).snapshot (builtins.getEnv "FLAKE_DEV_ROOT")')
ev() {
  taskset -c 2-15,18-31 nix eval --json --no-write-lock-file \
    --option allow-import-from-derivation false "path:$src#$1" --apply "$2"
}
ev nixosConfigurations 'builtins.mapAttrs (_: h: h.config.system.build.toplevel.drvPath)'
ev packages.x86_64-linux 'p: builtins.listToAttrs (map (name: {
  inherit name; value = p.${name}.drvPath;
}) ["environment" "rd05-slade" "desktop" "niri" "rd05-home-lan" "shell-completions"
    "slade-deploy-test" "slade-firmware" "slade-prepare" "terminal" "zsh"])'
ev checks.x86_64-linux 'c: { inherit (c.openwrt-slade) drvPath; desktop = c.gru-desktop.drvPath; }'
ev openwrtConfigurations.slade 's: let
  hash = v: builtins.hashString "sha256" (builtins.toJSON v);
  c = s.config;
in {
  planProfile = hash { inherit (s) plan profile; };
  config = hash (c // {
    firmware = c.firmware // { publicKey = builtins.hashFile "sha256" c.firmware.publicKey; };
    features = c.features // {
      ssh = c.features.ssh // { authorizedKey = builtins.hashFile "sha256" c.features.ssh.authorizedKey; };
    };
  });
}'
exports() {
  FLAKE_SOURCE="$1" taskset -c 2-15,18-31 nix eval --json --no-write-lock-file \
    --impure --option allow-import-from-derivation false --expr '
      let
        f = (builtins.getFlake ("path:" + builtins.getEnv "FLAKE_SOURCE")).outputs;
        names = v: if builtins.isAttrs v then builtins.attrNames v else builtins.typeOf v;
        nested = ["apps" "checks" "devShells" "legacyPackages" "packages" "deploy"];
      in builtins.mapAttrs (n: v:
        if builtins.elem n nested then builtins.mapAttrs (_: names) v
        else names v
      ) f'
}
exports "$src" | sha256sum
```

В начале миграции сохранить JSON `exports` от B0 вне snapshot. При отсутствии исходного store-пути восстановить snapshot ровно из ревизии B0 и проверить хеш. Сравнить с `exports "$src"` по именам в каждой ветке. Удаления и переименования запрещены. Разрешённые добавления: `nixosModules.environment`, `checks.x86_64-linux.nixos-module-environment` и новые проверки, явно названные в проекте. Другую новую запись сначала внести в строку шага по полному имени. Добавления из эксперимента автоматически не разрешены.

`jj`-прототип `vnnnxqys`, ревизия `a07db0aa33a144ab62a1a59586953d274527e836`, родитель B0. Проект лежит в соседнем change от B0. Смотреть через `jj diff -r vnnnxqys`, не наследовать, не переносить целиком и не публиковать.

В прототипе `packages/_environment.nix` выделяет список инструментов и дополнения, `nixosModules.environment` назначает пакет пользователю. `nixos/_session-profile.nix` выбирает исполнителей из данных; `packages/_sessions.nix` собирает Niri и TOML Umbriel без NixOS. `tests/prototype.nix` проверяет пользователя alice, замену shell на Bash, Niri и Umbriel по отдельности, порядок Umbriel → Niri, одинаковые пути конфигов в одиночной и двойной сессии, Foot и Chromium, запрет пустого списка, повторов и неизвестного имени. Оба валидатора запускаются в проверке. Тест `gru-desktop` дополнительно проверяет обратный порядок, ly и отсутствие браузера.

На B0 и прототипе прошёл `devenv test`. На прототипе прошли `devenv shell flake-test session-prototype` (`/nix/store/5vs902cbdvpdzlrzrh687qd2m5gs5zr9-session-prototype.drv`) и `devenv shell flake-test gru-desktop`. Совпали B0.1–18. Ни хосты, ни прошивку, ни VM для этого не собирали. Прототип проверяет границу, не запуск login на железе, не вынос всех ролей и не паритет инструментов при замене shell. В частности, замена на Bash в нём меняет весь пакет. На этапе 2 потребуются отдельные тесты полноценного альтернативного bundle, слоёв VCS, роли уведомлений и сетей.

Проверка примеров этапа 1: все 12 блоков Nix разбираются, восемь блоков данных вычисляются отдельно. Из 122 прямых назначений `settings` с учётом профилей 120 совпали с итоговыми значениями B0. Два списка `networking.firewall.allowedTCPPorts` и `allowedUDPPorts` совпали с определениями самого Tai Lung в `definitionsWithLocations`: итоговые списки дополнены модулями служб. Это сверка данных, не вычисление будущей композиции.

## Журнал миграции

Каждая строка ниже предусматривает отдельный описанный `jj change`. Если строку приходится дробить, до работы добавить подстроки, каждая проходит те же проверки. Никаких смешанных чисток. Сразу удалять заменённый код и переносить потребителей, тесты и ссылки. Для изменённых экспортов и сервисов [перегенерировать каталог](README.md#каталог), проверить diff. Не переписывать каталог вручную. Не трогать lock, приватные данные или живую систему.

Для каждой строки: проверить родителя и diff, вычислить все выходы B0.1–20, выполнить `taskset -c 2-15,18-31 devenv test` и получить независимое ревью готового изменения в чистом контексте. Не более двух кругов на шаг, после замечаний повторить проверки. Если входы недоступны, остаётся необъяснимое отличие или замечание, остановиться. Сохранить в строке change/revision, факт проверок, решение и результат ревью. Знак `= Bn` означает точное равенство с указанной версией всей таблицы, а не только отсутствие ошибок eval. Для каждого отличия записать полный новый путь, первый изменившийся вход из `nix-diff OLD.drv NEW.drv` и причину. Изменение самой проверки отметить отдельно. Сравнивать также с родителем, чтобы намеренное отличие не скрыло следующее. При сборке под `taskset` соблюдать лимиты машины.

Строки со звёздочкой меняют поведение или удаляют опции. Кроме общих проверок собрать каждую затронутую проверку через `devenv shell flake-test NAME`. Новые названия ниже предложены, их нет на базе. После **каждой** такой строки показать тесты, diff и пути, остановиться для решения; только принятые отличия образуют B1, B2 и далее. Не строить `tai-lung-toplevel` и `tai-lung-invariants` как обычный eval: они строят хост. Сначала согласовать расходы, если такой тест необходим. Никакого deploy, активации, подключения к машинам или подмены входов.

| Шаг | Статус / change | drvPath | Граница, решение и дополнительные проверки |
| --- | --- | --- | --- |
| 00 | готово, `13e9cbf2` | B0 | База и 219 опций, закрытые inputs доступны |
| P | изолирован, `vnnnxqys` | = B0.1–18 | Только эксперимент, новые проверки за пределами базы |
| D | проект, `oxzwuqqo` | = B0.1–20 | Ревью 1: уточнены сеть, защита политик и совместимость, Tai Lung, вход в сессии, PATH, экспорты и зона. Ревью 2: сохранены семь входов Intel, display-mirror и Solaar с альтернативными тестами. Согласовано |
| 01 | готово, `wukvzykq` | = B0.1–19; B0.20 + `checks.x86_64-linux.module-compatibility` | Разделены discovery и layout. `devenv test` и сборка `module-compatibility` прошли. Два круга ревью: закрыты пропуски имён в secrets, включая `result-*`, проверено отключение Solaar с заданными правилами. Хосты не менялись. |
| 01a | готово, `svtxvpmx` | = B0.1–19; имена как в 01 | Общие имена Prowlarr, независимые списки FlareSolverr и Music Fetch. Прошли `devenv test`, `tai-lung-settings`, `tai-lung-media-preferences`, `tai-lung-music-fetch`. Ревью без замечаний. Реализация Sanctum не менялась. |
| 02 | готово, `vmnzmysv` | = B0.1–19; имена как в 01 | Отделены LAN и диапазоны Tailscale. Прошли `devenv test`, `openwrt-slade`, `rd05-home-lan` и `tai-lung-settings`. Ревью без блокеров. На 03 проверить фильтрацию доменов Sanctum по изменённому CIDR Slade. |
| 03 | готово, `mmutwswn` | = B0.1–19; имена как в 02 | Slade переведён на данные. Прошли `devenv test`, `openwrt-slade`, `rd05-lab`, `rd05:net-test` и локальный `slade-deploy-test`, без сборки прошивки. Проверена фильтрация DNS по итоговой LAN. После ревью добавлены случаи отключённых сервисов, vhost и SSH-over-TLS. Второй круг без замечаний. |
| 04 | готово, `vuvxslpl` | = B0.1–19; + `nixosModules.environment`, проверки `nixos-module-environment`, `environment-bundle` | Пакет и модуль используют один набор из 60 инструментов. Прошли `devenv test`, семь проверок через `flake-test` и два круга ревью. В Zsh учтены три интеграции перед остальным PATH. Проверены Bash, другой пользователь, приоритеты старого и нового пути, отсутствие повторной установки. |
| 05 | готово, `zlmqnoqm` (`d3408d3c`) | = B0.1–19; + `user-account`, `user-wheel`, `nh-clean` и их `nixos-module-*` | Прошли `devenv test`, 10 `flake-test` и два круга ревью. Отдельный `environment` сохраняет `mkDefault` для групп, совместимый `user-environment` сохраняет прежний приоритет пустого списка. Проверены оба пути nh, `general` и uid/gid выбранного пользователя WSL. |
| 06 | готово, `ntsuslyv` (`98d9609e`) | = B0.1–19; + `nixos-host-data` | Aku, профили `system` и `personal`, проверка ролей и явных прав WSL и Incus. Раздельные импорты профилей сохранили порядок пакетов и групп. Проверены отключение Incus, переопределение пользователя и старый alias nh. Прошли `devenv test`, 10 `flake-test` и два круга ревью. После первого разделены ошибки выбора модулей и зависимостей. |
| 07 | готово, `pzqstssr` (`870a1d2b`) | = B0.1–19; + `wsl-no-wifi` и `nixos-module-wsl-no-wifi` | Lich выбирает общие профили, wheel и исключение Wi-Fi. У Aku сохранён iwd. Проверены bind mount, зависимость от `/mnt/z`, после первого ревью добавлены UUID обоих дисков и swap. Прошли `devenv test`, 7 `flake-test` и два круга ревью. |
| 08 | готово, `zpuypops` (`ea7dcd86`) | = B0.1–19; + `theme` в checks | Оба формата палитры и 13 drvPath совпали с 07 и 06. Проверены альтернативный цвет в QML, bat, hex, RGB и ANSI, GTK 3/4, dconf, XCursor, иконки и шрифты. Прошли `devenv test`, 10 `flake-test` и два круга ревью. После первого проверяются все 16 слотов и конкретный scope `markup.warning`. |
| 09 | готово, `plkyqyts` (`3d36a20d`) | = B0.1–19; + проверки `editor-choice` и `helix` | Общие цвета, Nix и клавиши, выбор `EDITOR` в профиле и хосте. Сохранены 13 drvPath и байты `kakrc`. Прошли `devenv test`, 10 `flake-test` и два круга ревью. Проверены оба редактора через Rex и передача пути из `nix-check-bin`, после первого ревью добавлены SHA-256 `kakrc` и реальный вызов из ZLE по Ctrl-X Ctrl-E. |
| 10 | готово, `lsxpynox` (`8e3ee66c`) | = B0.1–19; + модуль `browser`, проверки `nixos-module-browser`, `desktop-actions` | Foot, Chromium, отключение браузера и общие действия. Сверены KDL, TOML, argv IPC и which-key. Прошли `devenv test`, 12 `flake-test` и два круга ревью. Исправлена проверка повторов модификаторов и клавиш `ru`, после второго ревью сравниваются и множества привязок. |
| 11 | готово, `rospmyyx` (`1fbcf91e`) | = B0.1–19; + `desktop-login-vm` | Разделены KDL, TOML и запуск, сохранены aliases. У четырёх вариантов сессий совпали конфиги, команда входа и панель. Проверены F2 и смена сессии через greetd в обе стороны, единственный владелец уведомлений и очистка IPC. Прошли `devenv test`, 13 `flake-test` и два ревью. Добавлены блокировка после смены и отказ при дубле из двух определений. |
| 12 | готово, `qqysymlq` (`5287dde1`) | = B0.1–19 и экспорты 11 | Quickshell или mako, блокировка и таймеры отдельно. В четырёх VM проверены оба порядка сессий, единственный владелец D-Bus, доставка уведомлений, IPC истории и подтверждение блокировки. Прошли `devenv test`, 11 `flake-test` и ревью без замечаний. На шаге 21 при изменении каталога QML убрать временный патч внешней панели. |
| 13 | готово, `wrxqmrvu` (`feabf11d`) | = B0.1–19; + модули `mesh`, `mesh-tailscale`, их `nixos-module-*` и `nixos-enabled-mesh` | Смена и отключение сети проверены на Gru и Tai Lung, в том числе с профилем WG. Доверие интерфейсу независимо от порта. Два ревью: проверены вхождение IPv4 в сеть и альтернативные формы записи, добавлены проверки порта. После исправлений прошли `devenv test`, 11 `flake-test` и сверка 2044 имён и адресов. Deploy и Sanctum пока не менялись. |
| 14 | готово, `xqnsunxy` (`421c6822`) | = B0.1–19 и экспорты 13 | GUI и права helper отдельно от службы Gru. Прямой импорт upstream сохранил порядок пакетов. Проверены замена и отключение без запроса секрета, статус и управление из Quickshell. После первого ревью активный клиент проверяется также на Alice при любом выборе Gru. Повторно прошли `devenv test`, 11 `flake-test` и второе ревью. |
| 15 | готово, `wyvrkxxn` (`95e89443`) | = B0.1–19; + `desktop-components`, `nixos-module-desktop-components`, `gru-host-data` | Gru на данных. Сохранены порядок пакетов и групп Gru и WSL, PRIME и Disko. Два ревью: исправлены типы ID Solaar в YAML, проверки zram и клиента deploy-rs, отделены тестовые импорты от выбора машины. Проверены минимальная Gru, сессии, роли и отказ от pkexec. После исправлений прошли `devenv test` и 18 `flake-test`. |
| 16 | готово, `slxwpqkp` (`7e330c5f`) | = B0.1–19 и экспорты 15 | EFI, PRIME, Disko, тома, серверное окружение, аккаунты и четыре набора публичных ключей отделены. Восстановлен порядок групп, снимки с SSH и sudo совпали. Два ревью: усилены проверки групп и пакетов; исключение переименованного администратора из Browsec отклонено в `_tai-lung.nix:118`. Повторно прошли `devenv test` и 12 `flake-test`. |
| 17 | готово, `kqmwxuvx` (`2ced6e5b`) | = B0.1–19 и экспорты 16 | Разделены SSH, sudo, узел, маршруты и серверные интеграции. Сохранены снимки аккаунтов, SSH, sudo и deploy. Два ревью: подтверждены раздельные источники SSH и веб-ACL при активной mesh. Повторно прошли `devenv test`, 12 `flake-test` и локальный preflight. У `deploy-schema` и `deploy-activate` совпали `drvPath`; не строили, обе требуют сборки хоста. |
| 18* | на согласовании, `zwzmxvxz` (`eb268bfb`) | [6 изменений](#шаг-18-приоритеты-git-и-jj) относительно B0 и 17, добавлен `vcs-config-precedence` | Четыре красные регрессии, затем 14 успешных тестов VCS. Два ревью: устранено наследование настроек дочерним Git, проверены коды возврата. Повторно прошли `devenv test` и 18 `flake-test`. |
| 19* | ждёт | ожидает | Дополнения: красный тест → исправление → environment-completions, zsh-history |
| 20* | ждёт | ожидает | Область окружения: красный тест → исправление → shell-scope, zsh-history, gru-desktop, проверки environment и VCS |
| 21* | ждёт | ожидает | Только согласованные отличия темы. bat-theme, kakoune-workflow, quickshell-config, gru-desktop и тесты всех затронутых форматов |
| 22* | ждёт | ожидает | Только Europe/Moscow на Aku и Lich. aku, lich, wsl-network и проверка итоговой зоны |
| 23* | ждёт | ожидает | Проверить кандидатов на удаление по словарю. Если после переносов нет неиспользуемых внутренних опций, пропустить шаг. Для удалений показать список, отрицательные тесты и затронутые standalone/enabled/aggregate checks. Внешние входы сохраняются |
| 24 | ждёт | ожидает | Последний блок, Sanctum: вынести media, ACL, обход и зависимости. sanctum-media-invariants, tai-lung-media-preferences, tai-lung-music-fetch |
| 25 | ждёт | ожидает | Sanctum: реестр, HTTP, адреса, Git и частный HTTPS Pecunia, замена сети и выключение. sanctum-invariants, nixos-enabled-sanctum-git, pecunia, tai-lung-settings, openwrt-slade |
| 26 | ждёт | ожидает | Завершить данные Tai Lung, убрать переходный discovery. Все 5 хостов, все контракты Sanctum и повторная сверка DNS Slade |
| 27 | ждёт | ожидает | Проверить итоговые руководства, примеры и каталог; перед удалением документа показать результаты, затем удалить `docs/refactoring.md` и снова проверить |

### Шаг 18. Приоритеты Git и jj

На старых обёртках вместо личных `alias.st = personal` и `snapshot.max-new-file-size = "8MiB"` получались `status --short --branch` и `15MiB`. Обе команды записи пытались изменить файлы в store. Список путей `JJ_CONFIG` исправлял чтение, но не запись. Для jj добавлен первый системный источник. Для Git выбран `ETC_GITCONFIG`: передача через окружение меняла настройки штатного Git внутри алиаса. Смена имени по умолчанию пересобирает Git. Личные файлы и явные настройки автора остаются приоритетными.

Из эталонов поменялись B0.1–3, 5, 7 и 15. У всех трёх систем первая цепочка идёт через `activate → etc → dbus-1 → system-path → zsh`. Из `set-environment` исчезли только `GIT_AUTHOR_NAME`, `GIT_COMMITTER_NAME` и `JJ_USER`. Проверили 61 пакет и 150 прежних проверок. Восемь проверок получили новые зависимости, их код не менялся. Отдельно добавлена проверка VCS. Таблица показывает первый вход со знаком `+` после верхнего уровня в `nix-diff`.

| Выход | Новый `drvPath` | Первый новый вход по `nix-diff` | Причина |
| --- | --- | --- |
| `nixosConfigurations.aku` | `/nix/store/8zwi1plw28fd5a7a5fwkx5w6d492gsqm-nixos-system-aku-27.05.20261129.e713fda.drv` | `/nix/store/5627byv34csbj8a7kly8k2xx4z9b8kyv-activate.drv` | Новый login shell и удаление переменных автора из `set-environment`. |
| `nixosConfigurations.lich` | `/nix/store/4hi1acnd6f54ps1qywzqa0zgl296vhrc-nixos-system-lich-27.05.20261129.e713fda.drv` | `/nix/store/5h5nf9zw1lpib493wkiv9qn4d97gmjx4-activate.drv` | Та же смена shell и системного окружения WSL. |
| `nixosConfigurations.gru` | `/nix/store/vpgbyrwjmcr6l51d1k03cln06alil4gj-nixos-system-gru-27.05.20261129.e713fda.drv` | `/nix/store/m6sg8bywvw78v0f8xndr3vdi1b12dh4w-activate.drv` | Сменились shell и `set-environment`, настройки сессии прежние. |
| `packages.environment` | `/nix/store/k1vjsn1xpysr3v325pqfm1sl791662jz-zsh.drv` | `/nix/store/1kalkcykjn0kq4whvk46hdpvp11fxy2k-zsh.drv` | Сменились Zsh и его обёртка с путями Git, jj и jjui. |
| `packages.desktop` | `/nix/store/ybgqcd6mc3pzqiydx577w3p69sfdaw7a-niri-26.04.drv` | `/nix/store/2y2njr80613vy3vq02hsxirjcrfy6qj4-kakoune-2026.05.21.drv` | `EDITOR` указывает на новый Kakoune. Сам `packages.niri` прежний. |
| `packages.zsh` | `/nix/store/8w82lv2vgkwz1h8j6acjhssv7v0528gr-zsh.drv` | `/nix/store/jyk8pilbjcpf0c3rngk5i8yyaf45q9rr-zsh.drv` | `zshrc` ссылается на новый `env-completions`, состав дополнений не меняли. |
| `packages.completions` | `/nix/store/sziszlb8r1bhcy0v1xkz0zixsbpk61y1-env-completions.drv` | `/nix/store/fm67gca19v1x33yhaw6wnb1mp661gxvc-git.drv` | Объединение файлов из нового набора обёрток. |
| `packages.git` | `/nix/store/fm67gca19v1x33yhaw6wnb1mp661gxvc-git.drv` | `/nix/store/cijjf7x421xq5mw8pmdd23kcwxfn99m3-git.drv` | `ETC_GITCONFIG` задаёт слабый системный слой без экспорта пути. |
| `packages.jjui` | `/nix/store/cwca0rf0gnjqwkdh14x0yxr9wdd56xnf-jjui.drv` | `/nix/store/bdjwq5s6b2hi07nlk8aa5p1xsc9zaa2w-jjui.drv` | Обёртка ставит выбранный jj в PATH процесса. |
| `packages.jujutsu` | `/nix/store/x77ddmxk26j134fq5zlzal4r0cxrh661-jujutsu.drv` | `/nix/store/6a8w4s3hyxinj9annjrghf475j6qhfph-jj.drv` | Системный источник настроек до `/etc/jj`, без подмены `JJ_CONFIG`. |
| `packages.kakoune` | `/nix/store/2y2njr80613vy3vq02hsxirjcrfy6qj4-kakoune-2026.05.21.drv` | `/nix/store/azrg1d1jhs2a9h8v3bqx7x5987b7798r-kak.drv` | Обёртка редактора вызывает новые Git и jj. |
| `packages.pi` | `/nix/store/0x6yfzdi8x1dzziiifivd5lxmzv7zm09-pi-coding-agent.drv` | `/nix/store/fyxyfaxj0r9gmh86p3apb049qp1pnbm8-pi.drv` | Изменился вход `tuicr-agent-review`, настройки Pi прежние. |
| `packages.tuicr-agent-review` | `/nix/store/afffxr3khg5fp52ynzpcvm3ksiwli2lm-tuicr-agent-review-1.drv` | `/nix/store/x77ddmxk26j134fq5zlzal4r0cxrh661-jujutsu.drv` | В PATH `reviewctl` входит обёртка jj. |
| `checks.editor-choice` | `/nix/store/ghhydgsqb50hvy6qnnbhm6b1z26a3fih-editor-choice.drv` | `/nix/store/28kbgs78xzmnf4s7chh6q0pj7jhvgw4f-zsh.drv` | Обновились варианты Zsh с разными редакторами. |
| `checks.environment-bundle` | `/nix/store/3ckalscw0s927pzg1rf7d2x22dpm4rhf-environment-bundle.drv` | `/nix/store/7c8axv47k08498dwa4qq1sjpy7mpyvm3-bash-interactive.drv` | Оболочки с обновлёнными инструментами. |
| `checks.jj-prompt` | `/nix/store/4pcf1fr700mhv6y61gw6j0w975vcdqh8-jj-prompt.drv` | `/nix/store/x77ddmxk26j134fq5zlzal4r0cxrh661-jujutsu.drv` | Проверяется новый jj. |
| `checks.kakoune-workflow` | `/nix/store/1s459v0d2hlzp1gcxal7bm4bjdyg1k01-kakoune-workflow-tests.drv` | `/nix/store/2y2njr80613vy3vq02hsxirjcrfy6qj4-kakoune-2026.05.21.drv` | Работа редактора с новыми Git и jj. |
| `checks.nixos-host-data` | `/nix/store/c09ks8yxqcsi3vbkaajyvfhryrfd7ix3-nixos-host-data.drv` | `/nix/store/nysdvq5fd5p0wm2r134vvf3y1hhy1f2m-bash-interactive.drv` | Альтернативный Bash получает новые инструменты. |
| `checks.pi-runtime` | `/nix/store/wk5mysa391yx0pzyzc9a8n7f1zipldg1-pi-runtime-check.drv` | `/nix/store/0x6yfzdi8x1dzziiifivd5lxmzv7zm09-pi-coding-agent.drv` | Изменился пакет Pi через `tuicr-agent-review`. |
| `checks.tuicr-agent-review` | `/nix/store/2llz6sbczxrj1688dk6z00990ipm754w-tuicr-agent-review-tests.drv` | `/nix/store/x77ddmxk26j134fq5zlzal4r0cxrh661-jujutsu.drv` | Проверка вызывает новый jj. |
| `checks.vcs-config-precedence` | `/nix/store/d7bfc48sbzhcyn47hs1lmpvz6grzf2ww-vcs-config-precedence.drv` | нет | Новая проверка, включая чтение и запись, shell и jjui. |
| `checks.zsh-history` | `/nix/store/1j0fs5f61rdziz0qwhjpqkx3ga6zm0dr-zsh-history-tests.drv` | `/nix/store/8w82lv2vgkwz1h8j6acjhssv7v0528gr-zsh.drv` | Запуск обновлённого Zsh. |

### Приёмка

Показать десять реальных минимальных diff на итоговой схеме: (1) поменять терминал Gru, (2) выбрать shell пользователя, (3) отключить браузер, (4) сменить редактор, (5) поставить Umbriel первым, оставив обе сессии, (6) заменить сервер уведомлений, (7) отключить обход без утечки, (8) сменить mesh с другим CIDR, (9) изменить одну клавишу и цвет в двух форматах, (10) изменить доступ сервиса и проверить его исчезновение из DNS Slade. Для каждой роли указать фактическое число файлов, строк, зависимых программ и проверок отдельно для выбора уже существующей реализации и для добавления новой. Ожидание: выбор готового исполнителя меняет одно поле без правок потребителей. Новый композитор требует своего рендерера, IPC/старта и теста, новый сетевой исполнитель требует явной политики отказа. Не считать эти затраты нулевыми.

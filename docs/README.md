# Как работать с flake

Здесь собраны конфигурации NixOS и OpenWrt, общие модули и пакеты. Команды ниже запускай из корня репозитория. Сборка не меняет работающую систему. Для применения конфигурации нужен отдельный шаг.

## С чего начать

Понадобятся Nix с поддержкой flakes и [devenv](../README.md#development-environment). Если доступа к закрытым исходникам нет, начни с `devenv --profile ci test`. Для полного вычисления flake нужны закреплённые версии `skinem`, `browsec-headless` и `pecunia` в Nix store либо доступ к их репозиториям. [Как устроены входы и CI](../README.md#github-actions).

| Задача | Команда |
| --- | --- |
| Открыть окружение разработки | `devenv shell` |
| Проверить формат, сценарии и вычисление flake | `devenv test` |
| Посмотреть имена проверок для текущей системы | `devenv shell flake-test --list` |
| Запустить одну проверку, например для рабочего стола | `devenv shell flake-test gru-desktop` |
| Собрать пакет, например редактор | `devenv shell flake-build kakoune` |
| Собрать NixOS без активации | `devenv shell flake-host gru` |
| Применить конфигурацию на текущей машине с NixOS | `nh os switch` |
| Развернуть Tai Lung с Gru | [Обычный деплой, первый запуск и восстановление](../hosts/tai-lung/README.md) |

Обёртки `flake-build`, `flake-test` и `flake-host` оставляют ссылки на результаты в `.devenv/builds/`. Они используют [снимок рабочей копии](../tools/_sources.nix), включая новые и незакоммиченные файлы. Перед применением изменений посмотри `jj status` и `jj diff`. Сборка `flake-check` или `devenv --profile full test` запускает все проверки, включая сборки систем и тесты с виртуальными машинами.

## Git и jj

В `environment` обёртки Git и jj задают [имя по умолчанию](../profiles/author.nix). В NixOS его можно поменять через [`environment.vcsAuthor`](../nixos/README.md#login-shell). Электронную почту задай в личном конфиге. Личные настройки важнее настроек обёртки, настройки репозитория важнее личных. Последними применяются настройки Git worktree или jj workspace. Для Git включи в репозитории `extensions.worktreeConfig`.

Команды `git config --global` и `jj config set --user` пишут в обычные пользовательские файлы. В собранном Git команда `git config --system` указывает на неизменяемый файл в Nix store, который подключает `/etc/gitconfig`. Чтобы узнать, откуда взялось имя, выполни:

```sh
git config --show-scope --show-origin --get-all user.name
jj config list --include-overridden -T builtin_config_list_detailed user.name
```

Обёртки не заменяют заданные тобой `GIT_CONFIG_GLOBAL`, `GIT_CONFIG_SYSTEM` и `JJ_CONFIG`. Свой системный файл Git или `GIT_CONFIG_NOSYSTEM=1` исключает настройки обёртки Git. Явный `JJ_CONFIG`, даже пустой, заменяет системные и личные файлы jj, включая настройки обёртки. После обновления войди в новую сессию, чтобы не наследовать старые переменные автора.

## Хосты

| Профиль | Для чего нужен | Где менять |
| --- | --- | --- |
| `gru` | Рабочая станция с Niri, greetd, Quickshell, гибридной графикой и клиентом deploy-rs | [Настройки](../hosts/gru/default.nix), [оборудование](../hosts/gru/hardware.nix), [рабочий стол](../README.md#desktop-sessions), [Browsec](../nixos/README.md#browsec-on-gru) |
| `slade` | Роутер OpenWrt RD05, DHCP, DNS, Wi-Fi и firewall | [Настройки](../hosts/slade/default.nix), [оборудование](../hosts/slade/hardware.nix), [модули](../openwrt/default.nix) |
| `tai-lung` | Сервер Sanctum, медиатека и цель deploy-rs | [Настройки](../hosts/tai-lung/default.nix), [оборудование](../hosts/tai-lung/hardware.nix), [доступ](../nixos/README.md#tai-lung-deployment-access), [медиасервисы](../nixos/README.md#tai-lung-normal-operation) |
| `aku` | NixOS под WSL с Incus и клиентом deploy-rs | [Настройки](../hosts/aku/default.nix), [виртуализация](../nixos/features/vm.nix) |
| `lich` | NixOS под WSL без Incus, управление Wi-Fi оставлено за пределами гостевой системы | [Настройки](../hosts/lich/default.nix), [оборудование](../hosts/lich/hardware.nix), [отключение Wi-Fi](../nixos/features/wsl-no-wifi.nix) |

Профиль хоста выбирает цель для `flake-host`. Наличие профиля не делает машину целью удалённого деплоя. Для новых хостов в `hosts/<имя>/default.nix` задавай только значения. Общие данные хранятся в `profiles/`, оборудование и локальные привязки рядом с `default.nix`. [Загрузчик](../hosts/_hosts.nix) определяет платформу по `hardware.nix`. См. [пример для NixOS](../README.md#nixos).

Адреса домашней сети и резервирования DHCP меняй в [общих данных LAN](../profiles/home-lan.nix). Slade и Tai Lung используют [один расчёт адресов](../lib/lan-plan.nix). В [настройках Slade](../hosts/slade/default.nix) `features.sanctum.host` выбирает сервер. `dns` добавляет локальные имена, а `forwardWeb` отдельно разрешает проброс с WAN. HTTP- и HTTPS-порты меняй только в `sanctum.nginx` на сервере.

### Диски и данные

[Gru](../hosts/gru/_disko.nix) и [Tai Lung](../hosts/tai-lung/_disko.nix) используют Disko для описания уже размеченных дисков. В обеих схемах запрещено пересоздание существующих дисков. Это не инструкция по установке на чистый диск. После изменения схемы запусти `devenv shell flake-test gru-disko` или `devenv shell flake-test tai-lung-disko`.

На Tai Lung точки монтирования подтомов Btrfs перечислены в [схеме томов](../hosts/tai-lung/_volumes.nix). Копия настроек на том же диске не защищает от потери диска. [Состав копии и восстановление медиасервисов](../nixos/README.md#media-backup).

### Сервисы Tai Lung

- [Sanctum](../nixos/features/sanctum/default.nix) объединяет сервисы. Включай сервисы и задавай их параметры в [декларации хоста](../hosts/tai-lung/default.nix). Привязки к пакетам, секретам и другим службам находятся в [локальном модуле](../hosts/tai-lung/configuration.nix) и его импортах. Реестр связывает домены, порты, правила nginx и карточки [Homepage](../nixos/features/sanctum/homepage/default.nix).
- К `home.ssmirnovd.online` есть доступ из домашней сети и через Tailscale. Если домен разрешается в публичный адрес, одного включённого клиента Tailscale недостаточно. Карточки сервисов доступны отдельно от медиавиджетов и календаря. Для последних нужны `sanctum.homepage.overview.mediaWidgets` и отдельные ключи SOPS.
- [Browsec](../nixos/README.md#browsec-on-tai-lung), [медиатека](../nixos/README.md#optional-nixflix-stack), [музыка](../nixos/README.md#music-streaming), [мониторинг](../nixos/README.md#local-monitoring), [Skinem](../nixos/features/sanctum/skinem/README.md) и [Rex](../packages/rex/README.md#connecting-to-tai-lung) имеют отдельные инструкции по настройке и эксплуатации.
- Секреты хоста хранятся зашифрованными в `hosts/<имя>/secrets/`. Публичные SSH-ключи входят в конфигурацию. Приватные ключи и пароли не должны попадать в репозиторий, Nix store или журналы сборки.

## Если что-то пошло не так

| Симптом | Что проверить |
| --- | --- |
| `flake-deploy-route: not found` или обёртка не понимает `--ssh` | Выполни `devenv --profile tai-lung shell printenv FLAKE_HOST DEVENV_ROOT`. Сверь рабочую копию на Gru с нужной ревизией через `jj log -r '@ \| @- \| master@origin'`. |
| При входе под `deploy` отвечает `tailscale: tailnet policy does not permit` | Подключение перехватил встроенный Tailscale SSH. Для перехода на OpenSSH используй [первый деплой через 443](../hosts/tai-lung/README.md). Не расширяй доступ к `deploy` в tailnet. |
| SSH сообщает о смене ключа сервера | Сверь отпечаток ключа OpenSSH по независимому доверенному каналу. Не отключай проверку ключа ради деплоя. |
| Вход на рабочий стол Gru не проходит | Сначала отдели сбой greetd от сбоя композитора, затем проверь запуск Quickshell. См. [настройки сеанса](../README.md#desktop-sessions) и [модуль запуска](../nixos/features/desktop-session.nix). |
| После обновления пакета не применяется патч | Проверь правки [kak-fzf](../packages/kakoune/fzf-path.patch), [zsh-histdb](../packages/zsh/histdb-fzf.patch) и [Updaterr](../packages/updaterr/sidecar.patch). Перед удалением патча убедись, что новая версия сохранила нужное поведение. |

## Где менять код

| Что меняется | С чего начать |
| --- | --- |
| Состав flake и правила поиска модулей | [Архитектура](../README.md#architecture), [правила изменений](../README.md#change-rules) |
| Новый хост или общая функция NixOS | [Добавление хоста](../README.md#add-a-host), [добавление модуля](../README.md#add-a-feature), [справочник NixOS](../nixos/README.md) |
| Новый сервис Sanctum | [Регистрация, параметры и проверки](../nixos/README.md#add-a-sanctum-service) |
| Новый пакет, обёртка или программа в окружении | [Добавление пакета](../README.md#add-a-package), [карта пакетов](../README.md#package-map), [состав окружения](../packages/environment/_bundle.nix) |
| Терминал, браузер, сессия и уведомления | [Выбор программ](../README.md#desktop-sessions), [панель и запуск](../nixos/README.md#desktop-session-startup) |
| Оболочка, редактор, инструменты разработки | [Настройки пользователя](../nixos/README.md#login-shell), [Рабочее окружение](../README.md#terminal-workspace), [Rex](../packages/rex/README.md), [Pi](../packages/pi/README.md), [Claude Code](../README.md#claude-code), [ревью](../README.md#review-with-agents) |
| Команды разработки и CI | [devenv.nix](../devenv.nix), [обёртки](../tools/flake-dev.sh), [GitHub Actions](../.github/workflows/check.yml) |

При обновлении корневого `nixpkgs` в `flake.lock` запусти `python3 tools/sync_nixpkgs.py` и сохрани изменения `devenv.yaml` и `devenv.lock` вместе с ним. После изменения поведения исправь соответствующую инструкцию в том же коммите. `NOTES.md` и `user/NOTES.md` содержат исторические записи.

## Каталог

[Каталог](catalog.md) содержит имена хостов, целей деплоя, модулей, обёрток, сервисов Sanctum, пакетов и проверок. Например, имя из `packages.x86_64-linux` передай в `flake-build`, а имя из `checks.x86_64-linux` в `flake-test`. Наличие пакета в каталоге не означает, что он установлен на каждом хосте.

После изменения списка экспортов или включённых записей Sanctum обнови каталог из корня репозитория. Нужны те же входы, что и для вычисления flake:

```bash
catalog=$(mktemp) &&
  nix eval --impure --raw --expr 'import ./tools/_catalog.nix {}' > "$catalog" &&
  cp "$catalog" docs/catalog.md &&
  rm "$catalog"
```

[Генератор](../tools/_catalog.nix) берёт имена из вычисленной конфигурации. `devenv test` сравнивает результат с файлом в репозитории. Описания задач, доступов и последствий команд обновляются вручную.

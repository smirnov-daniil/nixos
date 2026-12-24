# Как деплоить Tai Lung с Gru

Запускай из корня репозитория на Gru. Деплой берёт текущую рабочую копию, включая незакоммиченные правки. Выбери одну команду и подтверди активацию в терминале.

## Обычный деплой

```bash
devenv --profile tai-lung shell flake-deploy
```

OpenSSH подключается к `deploy@tai-lung` через Tailscale с ключом `~/.ssh/tai-lung-deploy`. Пароль sudo не нужен. Если соединение идёт напрямую по домашней сети, обёртка сама включает `fastConnection`: недостающие пакеты копируются с Gru.

## Первый деплой или восстановление доступа

Если на сервере ещё нет пользователя `deploy` или Tailscale недоступен, используй публичный SSH:

```bash
devenv --profile tai-lung shell flake-deploy --ssh
```

Вход через `server@ssmirnovd.online:443` с ключом `~/.ssh/personal`. Понадобится пароль sudo пользователя `server`. После первой активации запускай обычный деплой без `--ssh`.

## Напрямую по LAN

```bash
devenv --profile tai-lung shell flake-deploy --lan
```

Обёртка определит локальный адрес Tai Lung через Tailscale и подключится к нему напрямую с `fastConnection`. Если Tailscale недоступен, укажи LAN-адрес **Tai Lung**, а не Gru, после `--lan`. Например, если адрес сервера `192.168.31.70`:

```bash
devenv --profile tai-lung shell flake-deploy --lan 192.168.31.70
```

Если выбранный маршрут недоступен, обёртка не переключится на публичный SSH. [Настройка ключей и прав](../../nixos/README.md#tai-lung-deployment-access).

# Первичный запуск и настройка Coinbase Onramp

Проверено 2026-07-20 по официальным материалам Coinbase: [Quickstart](https://docs.cdp.coinbase.com/onramp/introduction/quickstart), [Security Requirements](https://docs.cdp.coinbase.com/onramp/security-requirements), [API-key security](https://docs.cdp.coinbase.com/get-started/authentication/security-best-practices) и [Hosted Sandbox](https://docs.cdp.coinbase.com/onramp/additional-resources/sandbox-testing).

Главное правило: в этой интеграции есть **три разные настройки**, и они не заменяют друг друга.

| Настройка | Где задаётся | Что ограничивает | Не решает |
|---|---|---|---|
| IP allowlist Secret API Key | CDP Portal → API Keys → Secret API Key → Manage → Edit Key | С какого **исходящего IP сервера** CDP примет REST-запрос с этим ключом | `redirectUrl`, CORS, `clientIp` пользователя |
| Domain Allowlist Onramp/Offramp | CDP Portal → Payments → Onramp & Offramp → Domain Allowlist | Куда Coinbase может вернуть пользователя по `redirectUrl` | Доступ Secret API Key к API |
| `clientIp` в Session Token | Поле server-side запроса `POST /onramp/v1/token` | Привязывает сессию к конечному пользователю; private/loopback IP не принимается | IP allowlist ключа и Domain Allowlist |

`Wallets → Non-custodial Wallet → Clients` относится к Wallet SDK, а не к `redirectUrl` Hosted Onramp. CORS нашего backend endpoint — ещё одна независимая защита; в данном same-origin Rails-приложении CORS-заголовки не нужны.

## 1. Локально запустить приложение

Нужны Ruby версии из [`.ruby-version`](../.ruby-version) (`3.4.8`) и запущенный PostgreSQL, доступный по `config/database.yml`. Node.js и `npm` для самого Rails-приложения не требуются; `bin/dev` сам установит Ruby gem `foreman`, если его нет.

```bash
cp .env.example .env
bin/setup --skip-server
bin/dev
```

`bin/setup` установит Ruby gems, подготовит БД и очистит временные файлы. Затем откройте `http://localhost:3000`, зарегистрируйте пользователя и в разделе Account замените generated demo wallet на адрес, приватным ключом которого вы владеете.

Без CDP-ключей приложение запускается и позволяет проверить webhook simulator, но не создаёт session token и не вызывает Faucet.

## 2. Создать правильный CDP ключ

1. Создайте/выберите CDP project, подтвердите email и включите 2FA.
2. В **API Keys** создайте именно **Secret API Key**, алгоритм **Ed25519**. Client API Key предназначен для browser JSON-RPC и не подходит для Onramp/Offramp REST API.
3. Сохраните ID и secret вне репозитория. Файл ключа больше не обязательно скачивается автоматически; значения можно скопировать из диалога Portal.
4. Заполните `.env`:

```dotenv
ONRAMP_CDP_API_KEY_ID=<Secret API Key ID>
ONRAMP_CDP_API_KEY_SECRET=<Secret API Key secret>
ONRAMP_WEBHOOK_SECRET=local-only-random-secret

# Политика Cube: покупаем только USDC в сети Base.
ONRAMP_DEFAULT_BLOCKCHAINS=base
ONRAMP_DEFAULT_ASSETS=USDC
ONRAMP_DEFAULT_FIAT_CURRENCY=USD
ONRAMP_DEFAULT_COUNTRY=US
ONRAMP_DEFAULT_SUBDIVISION=CA
```

Ключ и secret остаются только на сервере. Браузер получает лишь одноразовый session token; он живёт пять минут и не должен логироваться или кэшироваться.

## 3. IP allowlist Secret API Key: development и production

Ограничение IP для **Secret API Key опционально**. Поэтому в локальной разработке достаточно выбрать **Opt-out of IP allowlisting** / не задавать IP list. Это не снижает требования к хранению ключа: `.env` не коммитится.

Если всё же включать ограничение, укажите публичный **egress IP машины, на которой работает Rails backend**. Для ноутбука за домашним NAT это внешний IP роутера (и при наличии IPv6 — соответствующий IPv6); для production — стабильный NAT/load-balancer IP или CIDR сервиса. Не указывайте:

- `127.0.0.1`, `::1`, `localhost` или private LAN IP;
- IP браузера/телефона пользователя;
- значение `ONRAMP_DEV_CLIENT_IP`;
- домен из `redirectUrl`.

Динамический домашний IP может измениться; тогда создание token/Faucet начнёт получать ошибку аутентификации/доступа **до открытия Coinbase widget**. Это диагностируется в Admin → API logs. В production IP allowlist рекомендуется включить после закрепления egress IP.

## 4. Hosted Sandbox на localhost

```dotenv
ONRAMP_SANDBOX=true
ONRAMP_APP_HOST=http://localhost:3000
# Официальный Quickstart использует 192.0.2.1 как local placeholder.
# В production всегда передаётся реальный IP конечного пользователя.
ONRAMP_DEV_CLIENT_IP=192.0.2.1
ONRAMP_TESTNET_FAUCET=true
```

`ONRAMP_SANDBOX=true` меняет **только** hosted URL на `pay-sandbox.coinbase.com`; Session Token API и Secret API Key остаются server-side. Hosted Sandbox проверяет Guest Checkout: карта `4242 4242 4242 4242` симулирует success, другая 16-значная карта — decline; списания и on-chain перевода нет.

`ONRAMP_DEV_CLIENT_IP` — не IP allowlist ключа. На localhost Rails видит `request.remote_ip` как `127.0.0.1`/`::1`, а Coinbase отклоняет такой `clientIp`. В этом приложении override работает только в `Rails.env.development?`; в production он игнорируется.

## 5. Domain Allowlist для `redirectUrl`

Официальный путь: **Payments → Onramp & Offramp → Domain Allowlist**. Добавьте origin, который фактически генерирует `ONRAMP_APP_HOST`, например `http://localhost:3000` для локального запуска или `https://onramp-staging.example.com` для stage. Не добавляйте path `/onramp/return`: entry `https://app.example.com` покрывает его sub-paths. Для production используйте HTTPS.

Документация Coinbase указывает, что непопадание `redirectUrl` в allowlist приводит к отсутствию возврата; в текущем Hosted Sandbox UI также может отображаться `Invalid returnTo param: domain not allowed.`. В обоих случаях причина — `redirectUrl`/Domain Allowlist, **не IP allowlist API key** и не Wallets → Clients.

Quickstart показывает `http://localhost:3000` как допустимый local `redirectUrl`. При этом документация не описывает отдельную Portal-страницу или отдельный allowlist именно для Hosted Sandbox. Поэтому не нужно документировать или предполагать «раздельный sandbox allowlist» без подтверждения в вашем Portal. Если текущий Portal не даёт добавить localhost либо виджет продолжает показывать `Invalid returnTo`:

1. Сверьте точное значение `ONRAMP_APP_HOST` (scheme, host и port) с entry в Payments.
2. Перезапустите `bin/dev` после изменения `.env` и сгенерируйте **новый** session token.
3. Не заменяйте Domain Allowlist настройкой IP ключа или Wallets → Clients.
4. Для проверки публичного origin используйте HTTPS tunnel/stage domain, добавьте именно его в Domain Allowlist, задайте его как `ONRAMP_APP_HOST` и откройте приложение через этот origin; для неописанного поведения Hosted Sandbox обратитесь в CDP support/Discord.

## 6. Live, Sandbox и webhook: границы

| Вещь | Hosted Sandbox | Live |
|---|---|---|
| `ONRAMP_SANDBOX` | `true` → `pay-sandbox.coinbase.com` | `false` → `pay.coinbase.com` |
| Платёж | Guest Checkout simulation, без денег и on-chain delivery | Реальные Coinbase/доступные payment flows |
| `clientIp` | Для local test разрешён placeholder из Quickstart | Реальный IP конечного пользователя |
| Secret API Key IP allowlist | То же ограничение исходящего IP backend; не зависит от URL widget | То же |
| Domain Allowlist | Проверяйте фактический `redirectUrl`; отдельный sandbox UI официально не описан | Production domain добавляется в Payments → Onramp & Offramp |
| Webhook | Не считать mock purchase доказательством delivery | Подписка и пример CLI документированы для `cdp env live` |

Hosted Sandbox, Headless v2 sandbox, CDP Faucet и webhook simulator — разные механизмы. Faucet отправляет настоящие тестовые токены в Base/Ethereum Sepolia, но не подтверждает Onramp purchase. Headless sandbox использует `partnerUserRef=sandbox-*` и `useApplePaySandbox`/`useGooglePaySandbox`; эти параметры не относятся к Hosted URL данного приложения.

## 7. Быстрый диагностический маршрут

| Симптом | Проверять первым |
|---|---|
| 401/403 или ошибка API **до** открытия widget | Secret API Key, Ed25519/JWT и IP allowlist исходящего backend IP |
| `400 ... private IP addresses are not allowed` | `ONRAMP_DEV_CLIENT_IP` в local development; это поле `clientIp`, не key allowlist |
| `Invalid returnTo param: domain not allowed` внутри widget | Точный `ONRAMP_APP_HOST` и Domain Allowlist в Payments; не Wallets → Clients и не key IP list |
| Widget открывается, но нет webhook | Публичный HTTPS receiver, subscription secret, подпись; Sandbox mock flow не доказывает доставку |

После любой правки `.env` перезапустите `bin/dev`. После правки ключа или ограничений API key новый session token создаётся только при следующем клике пользователя.

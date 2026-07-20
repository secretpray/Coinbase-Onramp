# Coinbase Onramp: архитектура, режимы работы, логирование и развитие

Документ описывает, как устроена интеграция Coinbase Onramp в этом приложении и в CDP вообще:
потоки данных, аутентификация, API-поверхность, вебхуки, режимы dev/test/prod, возможности
отладки и точки роста. Аудитория — профессиональный разработчик.

Ссылки ведут на официальную документацию CDP (актуальна на момент написания).
Отдельная карта границ Hosted sandbox, Headless sandbox, Faucet и webhooks —
[ONRAMP_ENVIRONMENTS.md](ONRAMP_ENVIRONMENTS.md).

---

## 1. Что такое Coinbase Onramp

Onramp конвертирует фиат в криптовалюту и отправляет её на произвольный адрес кошелька.
Пользователь платит картой / Apple Pay / Google Pay / ACH / с баланса Coinbase, Coinbase
выполняет KYC, платёж и on-chain отправку.

Два семейства интеграции ([welcome](https://docs.cdp.coinbase.com/onramp/introduction/welcome)):

| | Coinbase-hosted | Headless |
|---|---|---|
| UI | Виджет Coinbase (`pay.coinbase.com`) в popup/новой вкладке | Ваш UI, embedded Apple Pay / Google Pay |
| Сложность | Низкая: session token + URL | Высокая: Order API, свой чекаут, аппрув для прода |
| Когда | Веб-приложения, MVP, наш случай | Нативные/мобильные, полный контроль UX |

Параллельно существуют два поколения REST API:

- **v1** — `api.developer.coinbase.com/onramp/...`: session token, buy config/options/quote,
  transaction status/history. Это то, что использует hosted-виджет и наше приложение.
- **v2** — `api.cdp.coinbase.com/platform/v2/onramp/...`: `sessions` (URL + опционально
  котировка одним вызовом), `orders`. Новее, но hosted-quickstart построен на v1.

> [!NOTE]
> Hosted Sandbox по-прежнему документирует Guest Checkout для тестирования, а current
> Coinbase-hosted overview содержит дата-квалифицированное предупреждение о его будущем.
> Не делайте продуктовое обещание без проверки текущего onboarding и Config/Options API.

---

## 2. Компоненты и поток данных

```
┌────────┐   1. POST /onramp        ┌───────────────┐
│ Browser│ ───────────────────────▶ │  Rails app    │
└───┬────┘                          │               │
    │                               │  JwtGenerator │ 2. EdDSA JWT (120s, uri-bound)
    │  6. popup: pay(.sandbox)      │  Client       │ ──────────────┐
    │ ◀───────────────────────────  │  CreateSession│               ▼
    │    .coinbase.com/buy/...      │  BuildUrl     │   ┌───────────────────────┐
    │                               └───────┬───────┘   │ Coinbase CDP API      │
    │  7. платёж, KYC, on-chain             │           │  POST /onramp/v1/token│
    │ ────────────────────────────────────▶ │ 3. session│  GET  /buy/config     │
    │                                       │   token   │  GET  /buy/options    │
    │  8. redirectUrl → /onramp/return      │ ◀──────── │  POST /buy/quote      │
    │ ────────────────────────────────────▶ │           │  GET  .../transactions│
    │                                       │           └───────────┬───────────┘
    │                               ┌───────┴───────┐               │
    │                               │ WebhookEvent  │ 5. webhook    │
    │                               │ → ProcessJob  │ ◀─────────────┘
    │                               │ → OnrampTx    │   onramp.transaction.*
    │                               │ → credit once │
    │                               └───────────────┘
```

Ключевые инварианты:

- **Сервер подписывает, браузер не видит ключи.** CDP Secret API Key живёт только на бэкенде
  (backend-proxy pattern). Каждый запрос к CDP подписан свежим JWT.
- **Session token связывает кошелёк с виджетом.** Токен одноразовый, TTL 5 минут, выпускается
  per user session.
- **Источник истины о платеже — Coinbase.** Локальное состояние строится из вебхуков +
  Transaction API, а не из редиректа пользователя.
- **Идемпотентность и порядок:** дедупликация вебхуков по `X-Hook0-Id`, upsert транзакций по
  `transactionId`, терминальный статус не откатывается поздним событием, начисление баланса
  ровно один раз (`balance_credited`).

---

## 3. Аутентификация: EdDSA JWT

[JWT Authentication](https://docs.cdp.coinbase.com/get-started/authentication/jwt-authentication),
[API v2 Authentication](https://docs.cdp.coinbase.com/api-reference/v2/authentication).

- Secret API Key в CDP Portal: `key id` (UUID) + `secret` (base64 64 байта = 32 seed ‖ 32 pubkey),
  алгоритм **Ed25519** (по умолчанию; ECDSA P-256 — legacy для Coinbase App/Advanced Trade SDK).
- JWT: header `{ alg: "EdDSA", typ: "JWT", kid: <key id>, nonce: <random 16 hex> }`,
  claims `{ sub: <key id>, iss: "cdp", aud: ["cdp_service"], nbf, exp: nbf+120,
  uri: "METHOD host/path" }`.
- `uri` должен **точно** совпадать с вызываемым host+path (без query), метод — uppercase.
  Расхождение — причина №1 ошибок 401. Для v2 platform путь включает `/platform`.
- Токен живёт 2 минуты и генерируется **на каждый запрос** (кэшировать нельзя), поэтому часы
  сервера должны быть синхронизированы (NTP).
- Готcha Ruby: с jwt 3.x EdDSA вынесен в гем `jwt-eddsa` (нужен ещё `ed25519`);
  в jwt 2.x EdDSA реализован через RbNaCl, а не через гем `ed25519` — официальный Ruby-сэмпл
  CDP при этом молча предполагает jwt 2.x + RbNaCl. Мы используем `jwt ~> 3.1` + `jwt-eddsa`.

Наша реализация — `app/services/coinbase/jwt_generator.rb`:

```ruby
decoded = Base64.decode64(@settings.cdp_api_key_secret)      # 64 байта
signing_key = Ed25519::SigningKey.new(decoded[0, 32])        # первые 32 = seed
header = { alg: "EdDSA", typ: "JWT", kid: key_id, nonce: SecureRandom.hex(16) }
claims = { sub: key_id, iss: "cdp", aud: ["cdp_service"],
           nbf: now, exp: now + 120, uri: "POST api.developer.coinbase.com/onramp/v1/token" }
JWT.encode(claims, signing_key, "EdDSA", header)
```

Отладка подписи вне приложения: [`cdpcurl`](https://www.npmjs.com/package/@coinbase/cdpcurl)
(`cdpcurl -X POST ... -k cdp_api_key.json`) — самый быстрый способ отделить проблемы ключа
от проблем приложения.

---

## 4. Session Token API

[Create session token](https://docs.cdp.coinbase.com/api-reference/rest-api/onramp-offramp/create-session-token),
[Quickstart](https://docs.cdp.coinbase.com/onramp/introduction/quickstart).

`POST /onramp/v1/token`:

```json
{
  "addresses": [{ "address": "0x...", "blockchains": ["base", "ethereum"] }],
  "assets": ["USDC", "ETH"],
  "clientIp": "203.0.113.10"
}
```

- `addresses` — по адресу на сеть; `assets` — фильтр тикеров; `destinationWallets` — deprecated.
- `clientIp` — **реальный IP пользователя**: привязывает котировку/сессию к клиенту и нужен для
  антифрода. Доки явно запрещают доверять сырому `X-Forwarded-For` (spoofable). В Rails —
  `request.remote_ip` с корректно настроенными trusted proxies за балансировщиком/Cloudflare.
- Ответ: `{ "token": "...", "channel_id": "" }` (`channel_id` — резерв). Токен **одноразовый,
  5 минут**. Один и тот же endpoint обслуживает и offramp.

Наш сервис: `Coinbase::CreateSessionToken`. Он передаёт ровно выбранные asset/network, а в
production отказывается выпускать токен для автоматически созданного demo-адреса. Адрес, актив
и сеть записываются снимком в `OnrampSession`; это предотвращает подмену при последующем webhook.

> **Локальная разработка:** на `localhost` `request.remote_ip` — это `::1`/`127.0.0.1`, и
> Coinbase отвечает `400 InvalidRequest: private IP addresses are not allowed` ещё до открытия
> виджета. `GetBuyQuote` (buy/quote) этой проблемы не имеет — `clientIp` там не передаётся вовсе,
> ломается только «Continue to Coinbase». Решение и переменная `ONRAMP_DEV_CLIENT_IP` — в
> разделе 9 «Режимы: разработка».

---

## 5. Hosted-виджет: сборка URL

[Generating an Onramp URL](https://docs.cdp.coinbase.com/onramp/coinbase-hosted-onramp/generating-onramp-url).

База: `https://pay.coinbase.com/buy/select-asset` (sandbox: `https://pay-sandbox.coinbase.com/...`).

| Параметр | Назначение |
|---|---|
| `sessionToken` | Обязателен (secure-init) |
| `partnerUserRef` | Ваш ID пользователя, **< 50 chars**; без него Transaction Status API не вернёт его транзакции |
| `redirectUrl` | Куда вернуть пользователя. Domain Allowlist: `Payments → Onramp & Offramp`; это не `Wallets → Clients` и не IP allowlist Secret API Key. Официально неразрешённый production URL игнорируется; текущий Hosted UI может показать `Invalid returnTo param: domain not allowed.`. Coinbase не документирует отдельный Hosted Sandbox Portal-экран, поэтому не считаем разные Sandbox/Live allowlist установленным фактом: сверяем exact scheme/host/port `ONRAMP_APP_HOST`. |
| `defaultAsset`, `defaultNetwork` | Предвыбор актива/сети |
| `presetFiatAmount` (USD/CAD/GBP/EUR), `presetCryptoAmount` | Предзаполнение суммы (fiat игнорируется, если задан crypto) |
| `fiatCurrency`, `defaultPaymentMethod`, `defaultExperience` (`buy`/`send`) | Пресеты |
| `quoteId` | Появляется в one-click URL из Buy Quote API |

Наша реализация: `Coinbase::BuildOnrampUrl` с whitelist-подходом к параметрам
(`ALLOWED_PARAMS`, `compact_blank`) — защита от инъекции произвольных query-параметров.

Виджет **нельзя iframe-ить** — только popup/новая вкладка (у нас `popup_controller.js`,
420×720). Мобильные — Chrome Custom Tabs / SFSafariViewController, не WebView (Passkeys).

---

## 6. Supporting APIs: config / options / quote

[Countries & Currencies](https://docs.cdp.coinbase.com/onramp/coinbase-hosted-onramp/countries-&-currencies),
[Generating Quotes](https://docs.cdp.coinbase.com/onramp/coinbase-hosted-onramp/generating-quotes).

- `GET /onramp/v1/buy/config` — страны, subdivisions и методы оплаты. В Cube это fallback:
  продуктовая политика задана через `ONRAMP_DEFAULT_BLOCKCHAINS=base` и
  `ONRAMP_DEFAULT_ASSETS=USDC`.
- `GET /onramp/v1/buy/options?country=US&subdivision=NY` — payment currencies с лимитами
  min/max по методам и purchase currencies с сетями (`chain_id`, `contract_address`). Он
  вызывается только если соответствующее значение ENV-политики не задано.
- `POST /onramp/v1/buy/quote` — оценка комиссий/курса; с `destination_address` вернёт готовый
  one-click `onramp_url`. **Rate limit 10 rps** — у нас вызывается только по кнопке «Get quote».
  Котировка — оценка, не обязательство.

Когда ENV задаёт оба значения, форма не делает discovery-запрос и показывает только разрешённую
пару Cube: USDC на Base. Если значение отсутствует, она читает Buy Config, затем Buy Options для
настроенной страны/subdivision, кэширует ответ на час и всё равно повторяет серверную проверку.
Подмена HTML-параметров не создаст несовместимый Session Token.

---

## 7. Transaction Status / History APIs

[Transaction Status & History](https://docs.cdp.coinbase.com/onramp/core-features/transaction-status).

- `GET /onramp/v1/buy/user/{partner_user_ref}/transactions` — транзакции конкретного ref
  (мы генерируем `u<user.id>-<rand>` и храним в `OnrampSession`).
- `GET /onramp/v1/buy/transactions?start_date&end_date&page_key&page_size` — глобальная
  история (только терминальные SUCCESS/FAILED), для реконсиляции.

Статусы: `ONRAMP_TRANSACTION_STATUS_IN_PROGRESS | _SUCCESS | _FAILED`. Поля — snake_case
(у вебхуков — camelCase!); нормализация обеих форм: `Coinbase::TransactionAttributes`.
Нюансы: `txHash: "0x"` = «ещё нет хэша», `completedAt: "0001-01-01T00:00:00Z"` = «не завершено»
(оба случая нормализуются в `nil`).

Зачем API, если есть вебхуки: при **abandonment** (пользователь закрыл виджет) Coinbase
**не шлёт** терминальное событие, а доставка вебхуков в принципе не гарантирована. Поэтому —
ручной sync, админский history-sync и периодический `SyncTransactionsJob`
(`config/recurring.yml`, каждые 15 мин, no-op без ключей). Job берёт начало от первой локальной
сессии, а оба sync-сервиса проходят все страницы API; это устраняет постоянную «дыру» после
долгой недоступности приложения.

---

## 8. Вебхуки

[Onramp & Offramp Webhooks](https://docs.cdp.coinbase.com/webhooks/onramp),
[Verify Signatures](https://docs.cdp.coinbase.com/webhooks/verify-signatures).

### Подписка

```bash
cdp data webhooks subscriptions create \
  description="Onramp transaction status webhook" \
  'eventTypes:=["onramp.transaction.created","onramp.transaction.updated","onramp.transaction.success","onramp.transaction.failed"]' \
  target.url=https://<host>/webhooks/coinbase target.method=POST 'labels:={}' isEnabled:=true
```

Ответ содержит `metadata.secret` — **это и есть webhook signing secret** (у нас
`ONRAMP_WEBHOOK_SECRET`). `update` подписки — полная замена всех полей. Подписки
**авто-отключаются** при устойчивых сбоях доставки — нужен мониторинг (см. §13).

Официальный пример создаёт подписку в `cdp env live`. Документация не обещает
webhook-доставку для mock-покупки Hosted Sandbox, поэтому sandbox-успех не служит
проверкой внешней границы Coinbase → receiver. `Webhooks::SimulateEvent` тестирует
только наш receiver и полезен именно для этого; provider delivery проверяется через
публичный HTTPS URL и реальную Live-подписку.

### События и payload

Flat camelCase JSON (не envelope): `eventType`, `transactionId`, `status`, `partnerUserRef`,
`walletAddress`, `purchaseCurrency/Network/Amount`, `paymentSubtotal/Total/TotalUsd`,
`coinbaseFee`, `networkFee`, `exchangeRate`, `paymentMethod`, `country`, `txHash`,
`createdAt`, `completedAt`. Headless-заказы имеют другую форму (`orderId`, строковые суммы,
`fees[]`, статусы `ONRAMP_ORDER_STATUS_*`) — важно, если смешивать флоу.

### Верификация подписи

Заголовок `X-Hook0-Signature: t=<unix>,h=<имена заголовков>,v1=<hex>`:

- `v1` = hex HMAC-SHA256(secret, `"{t}.{h}.{значения заголовков из h через '.'}.{rawBody}"`)

Правила: считать HMAC **только по сырому телу** (`request.raw_post`; пересериализация JSON
ломает подпись), сравнение timing-safe (`Rack::Utils.secure_compare`), окно реплея 5 минут.
Наша реализация и тесты (v1, tampered body, stale): `app/services/webhooks/verify_signature.rb`,
`test/services/webhooks/verify_signature_test.rb`.

### Конвейер обработки (best practices из доков)

Валидный webhook получает быстрый 2xx → асинхронная обработка. Невалидная подпись получает 400.
Наш `POST /webhooks/coinbase`:

1. Парсит JSON (400 на мусор), проверяет v1 и `X-Hook0-Id` (400 на невалидную доставку),
   затем дедуплицирует по `X-Hook0-Id` (уникальный индекс `WebhookEvent`).
2. Сохраняет только валидную доставку и ограничивает частоту запросов по IP.
3. Валидные onramp-события → `ProcessWebhookEventJob` → `Webhooks::ProcessEvent`:
   атрибуция через `OnrampSession.partner_user_ref` → проверка снимка wallet/assets/blockchains →
   monotonic upsert `OnrampTransaction` →
   `credit_balance!` ровно один раз и только по `payment_total_usd` (не-USD сумма не
   маскируется под USD). Ошибки (например, неизвестный ref) пишутся в
   `processing_error` с кнопкой «Reprocess».

---

## 9. Четыре независимых контура тестирования

| Контур | Триггер | Проверяет | Не проверяет |
|---|---|---|---|
| Hosted Onramp sandbox | `pay-sandbox.coinbase.com` + v1 session token | Guest Checkout UI, токен, popup/redirect | Coinbase-account flow, реальную оплату/chain transfer, testnet |
| Headless v2 sandbox | `partnerUserRef=sandbox-*`, локально `useApplePaySandbox=true`/`useGooglePaySandbox=true` | Apple Pay/Google Pay payment link в webview/iframe | Hosted popup flow |
| CDP Faucet | `POST /platform/v2/evm/faucet` | Реальную доставку testnet-актива и explorer hash | Покупку, KYC, Onramp session/webhook |
| Webhook simulator | Admin → Simulator | Нашу подпись, очередь, upsert и идемпотентность | Доставку Coinbase на публичный endpoint |

Они могут запускаться рядом, но не включают друг друга. В частности, Faucet не
создаёт Onramp-transaction, а sandbox-result не должен автоматически запрашивать
testnet-монеты или начислять локальный баланс.

### Hosted Onramp sandbox

`ONRAMP_SANDBOX=true` меняет только host готового v1 Hosted URL на
`pay-sandbox.coinbase.com`. Это Guest Checkout sandbox: карта `4242 4242 4242 4242`
симулирует успех, другая 16-значная карта — decline; допустимы тестовые US
контактные/платёжные данные и любой шестизначный verification code. Денег и
on-chain перевода нет. Для authenticated Coinbase user flow Coinbase направляет
в production.

Current Hosted Onramp overview содержит дата-квалифицированное предупреждение о
Guest Checkout и направляет к Headless Onramp. Из-за его формулировки после указанной
даты этот sandbox годится для регрессии существующего hosted flow, но не должен
становиться гарантией будущего продуктового guest experience без подтверждения Coinbase.

### Headless v2 sandbox

Headless — другой продукт: `Create Onramp Order API` возвращает payment link,
который встраивается как iframe/webview. В sandbox его `partnerUserRef` начинается
с `sandbox-`; в localhost payment link дополняется `useApplePaySandbox=true` либо
`useGooglePaySandbox=true`. Эти параметры не относятся к Hosted URL и не лечат
`returnTo` allowlist.

Официальный web demo Coinbase разделяет эти контуры: `app/api/session/route.ts`
создаёт v1 token для Hosted Onramp, а `app/api/apple-pay/order/route.ts` создаёт
Headless v2 order, ставит `sandbox-` и только frontend Apple Pay добавляет
`useApplePaySandbox=true` для localhost. В demo нет receiver route для
`onramp.transaction.*`; он использует transaction-history polling. Это полезный
reference wiring, но спецификация берётся из документации CDP.

## 10. Режимы: разработка / тестирование / прод

### Разработка

- `ONRAMP_SANDBOX=true` → Hosted Guest Checkout на `pay-sandbox.coinbase.com`: карта
  `4242 4242 4242 4242` = успех, другой 16-значный номер = decline, любой шестизначный
  verification code, тестовые US контактные/платёжные данные
  ([Sandbox Testing](https://docs.cdp.coinbase.com/onramp/additional-resources/sandbox-testing)).
- **Webhook simulator** (Admin → Simulator): подписывает docs-shaped payload актуальным v1 нашим секретом и
  шлёт на свой endpoint — весь конвейер без туннеля и подписки. SUCCESS/FAILED переиспользуют
  последнюю in-progress транзакцию → проверяются и переходы статусов.
- Реальные вебхуки локально: HTTPS tunnel + Live подписка на туннельный URL. Hosted Sandbox
  не является доказательством доставки: Coinbase не документирует webhook-event как результат
  его mock purchase.
- **`clientIp` на localhost.** Обратная сторона предыдущего пункта: не входящий вебхук, а
  исходящий запрос `CreateSessionToken` — `request.remote_ip` на localhost приватный
  (`::1`/`127.0.0.1`), Coinbase отвечает `400 private IP addresses are not allowed`.
  `ONRAMP_DEV_CLIENT_IP=192.0.2.1` в `.env` — официальный local placeholder из Quickstart
  (только `Rails.env.development?`, вне development оверрайд невозможен) — подставляется
  вместо `request.remote_ip` именно в
  `CreateSessionToken`; `OnrampSession#client_ip` (аудит-поле) по-прежнему хранит настоящий
  `request.remote_ip`, а не подмену. Если переменная не задана, `OnrampController#create`
  отклоняет запрос до похода к Coinbase (без лишней записи в `ApiLog`), а страница Top up
  заранее показывает баннер.
- Без CDP-ключей приложение работает в «режиме настройки»: дашборд показывает статус конфигурации.
- **Реальное тестовое пополнение.** Sandbox Onramp симулирует оплату, но не создаёт on-chain
  баланс. Поэтому на странице пополнения в `Rails.env.development?` есть отдельное явное
  действие CDP Faucet: `POST https://api.cdp.coinbase.com/platform/v2/evm/faucet` с тем же
  CDP EdDSA JWT, но с `uri` для хоста `api.cdp.coinbase.com`. Поддерживаются
  `base-sepolia` и `ethereum-sepolia`, токены `eth`, `usdc`, `eurc`, `cbbtc`.
  Оно доступно только при `ONRAMP_TESTNET_FAUCET=true` (по умолчанию в development), CDP-ключах
  и пользовательском, а не сгенерированном demo-адресе. В production действие жёстко выключено.
  Ответ `transactionHash` показывается ссылкой на Base Sepolia Explorer для Base Sepolia.
  Лимиты rolling 24 ч применяются одновременно к CDP-пользователю и адресу: ETH
  0.0001/request, 0.1/day; USDC/EURC 1/request, 10/day; cbBTC 0.0001/request, 0.001/day.
  Это отдельный подтверждаемый вызов, а не автоматический побочный эффект «покупки» в sandbox:
  так UX-проверка и реальная тестовая транзакция не смешиваются, а 429 остаётся понятным
  ограничением крана.
- Debug-меню в живом виджете: 10 кликов по «Secured» в футере → Actions → «Enable Mocked Buy and Send».
- **`redirectUrl` Domain Allowlist.** Domain добавляется в CDP Portal → Payments → Onramp &
  Offramp. Это не Wallets → Clients и не IP allowlist Secret API Key. Quickstart показывает
  localhost как local `redirectUrl`, но Coinbase не документирует отдельный Hosted Sandbox
  Portal-экран. При `Invalid returnTo param: domain not allowed.` сверяем exact origin
  `ONRAMP_APP_HOST` и entry в Payments; не утверждаем без подтверждения, что для Hosted
  Sandbox существует отдельный allowlist.

### Тестирование (код)

- `test_helper` задаёт throwaway-ключи в `ENV` до загрузки окружения (никаких `.env.test` с
  секретами в репо).
- WebMock для API-клиента; реальная Ed25519-пара для проверки JWT (декодируем и сверяем
  claims/header); табличные тесты подписи вебхука; интеграционные тесты webhook и Onramp
  controller (выбранная пара, scoped return, дедупликация, инвалид-подпись, malformed JSON).

### Прод

- Trial mode включён по умолчанию (лимиты не публикуются) → полный доступ через
  [onboarding-форму](https://support.cdp.coinbase.com/onramp-onboarding).
- Domain Allowlist `redirectUrl`: CDP Portal → Payments → Onramp & Offramp. Wallet SDK
  Clients и IP allowlist Secret API Key для этого не подходят. Coinbase не документирует
  отдельный Hosted Sandbox Portal-экран; сверяйте exact `ONRAMP_APP_HOST`.
- Эндпоинты, выпускающие session token, обязаны требовать вашу аутентификацию (у нас Devise)
  и не отдавать permissive CORS ([Security Requirements](https://docs.cdp.coinbase.com/onramp/security-requirements)).
- Rate limits: buy quote 10 rps; v2 platform 500 writes / 600 reads за 10 с.

---

## 11. Логирование и отладка

| Инструмент | Где | Что даёт |
|---|---|---|
| `ApiLog` | Admin → API logs | Каждый исходящий вызов CDP: service/method/url, тела запроса/ответа (jsonb), HTTP-статус, длительность, пользователь. Token-поля и `sessionToken` в URL маскируются перед сохранением. |
| `WebhookEvent` | Admin → Webhook events | Каждая доставка: payload, валидность подписи, processed/error, received/processed_at, связь с транзакцией, **reprocess** |
| `OnrampSession` | БД | Зашифрованные token/URL, привязка ref → user, снимки wallet/assets/blockchains и sandbox-флаг |
| Simulator | Admin → Simulator | Прогон конвейера без Coinbase |
| `cdpcurl` | CLI | Проверка ключей/запросов вне приложения |
| Recurring sync | `config/recurring.yml` | Регулярная реконсиляция; Admin → Stats имеет ручной full-sync |
| Логи Rails | `log/` | `Coinbase::Client` пишет warning при сбое записи ApiLog, не роняя основной запрос |

---

## 12. Карта реализации (этот репозиторий)

```
app/services/coinbase/    JwtGenerator, Client (Faraday+retry+ApiLog), CreateSessionToken,
                          BuildOnrampUrl, GetBuyOptions(1h cache), GetBuyQuote,
                          SyncUserTransactions, SyncAllTransactions, TransactionAttributes,
                          AttributeTransaction, ValidateSessionPurchase, RequestTestnetFunds
app/services/webhooks/    VerifySignature, ProcessEvent, SimulateEvent
app/models/               OnrampTransaction (upsert + credit_balance!), OnrampSession,
                          WebhookEvent, ApiLog, Account (wallet/token), User/UserProfile/OauthAccount (Cube-модель)
app/controllers/          OnrampController (new/create/quote/return), TransactionsController(+sync),
                          StatsController, Admin::{ApiLogs,WebhookEvents,WebhookSimulators,Stats},
                          Webhooks::CoinbaseController
app/jobs/                 ProcessWebhookEventJob, SyncTransactionsJob (+ config/recurring.yml)
test/                     jwt, signature v1, process_event, client (webmock), модели, контроллеры Onramp/webhook
```

---

## 13. Что улучшить/расширить (по убыванию реальной пользы)

1. **Headless Onramp (Apple Pay / Google Pay в нашем UI).** Нужен, если требуется собственный
   checkout и больше контроля над UX. Order API + свой чекаут; в проде нужен аппрув.
   Начало: [headless overview](https://docs.cdp.coinbase.com/onramp/headless-onramp/overview).
   Объём: отдельный фронтенд-флоу, обработка `onramp.transaction.*` с формой заказов (`orderId`,
   `fees[]`), `sandbox-` префикс `partnerUserRef` для тестов.
2. **Мониторинг подписки вебхуков.** Доки рекомендуют периодически проверять `isEnabled`
   (подписки авто-отключаются при сбоях). Реализация: recurring job → CDP CLI/API
   `webhooks subscriptions list` → алерт (у нас в Cube есть notification-инфраструктура).
3. **Геолокация и динамические опции.** Форма уже использует `buy/options` для настроенной
   страны/subdivision; следующим шагом будет безопасно определять эти параметры для каждого
   пользователя вместо одного deployment default.
4. **One-click URL через quote (`quoteId`).** `GetBuyQuote` с `destination_address` возвращает
   готовый `onramp_url` с залоченной котировкой — меньше шагов в виджете. Локально: в
   `OnrampController#create` заменить сборку URL на ответ quote.
5. **Offramp.** Тот же token endpoint + `https://pay.coinbase.com/v3/sell/input`
   (`partnerUserRef` и `redirectUrl` обязательны), события `offramp.transaction.*` — кодовая
   база вебхуков/логов готова, нужен UI и разрешение в CDP.
6. **Метрики.** В Cube есть `prometheus-client`: счётчики/гистограммы по статусам транзакций,
   длительности API-вызовов, доле failed webhook-доставок.
7. **Мульти-адреса.** `addresses[]` поддерживает несколько сетей/адресов — полезно, если у
   пользователя разные адреса под BTC/EVM/Solana.
8. **Миграция на v2 Sessions API.** Один вызов вместо token+URL (+ котировка сразу). Имеет
   смысл делать вместе с п.1, не отдельно.

Нецелесообразно сейчас: SIWE-верификация кошелька (в Cube адрес выдаёт бэкенд, подписывать
нечего), кастомный листинг активов сверх buy/options, свой KYC-flow (это территория Coinbase).

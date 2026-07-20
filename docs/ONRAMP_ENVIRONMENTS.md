# Coinbase Onramp: границы sandbox, эмуляции, testnet и webhooks

Проверено 2026-07-20 по официальной документации Coinbase и по исходному коду
[`coinbase/onramp-demo-application`](https://github.com/coinbase/onramp-demo-application),
commit `565978a` (2026-04-29). Цель этого документа — не смешивать четыре механизма,
которые внешне все выглядят как «тестовый Onramp».

## Короткий ответ

| Механизм | Контур | Триггер | Результат | Не является |
|---|---|---|---|---|
| Hosted Onramp sandbox | v1 hosted widget | `pay-sandbox.coinbase.com` + session token | Смоделированный Guest Checkout | testnet-переводом, Headless sandbox, доказательством webhook-доставки |
| Headless sandbox | v2 order + payment link | `partnerUserRef: sandbox-*`; локально `useApplePaySandbox=true` / `useGooglePaySandbox=true` | Фейковая форма оплаты без списания | Hosted widget sandbox |
| CDP Faucet | Onchain Tools v2 | `POST /platform/v2/evm/faucet` | Настоящая транзакция в Base/Ethereum Sepolia | Покупкой фиата или Onramp-транзакцией |
| Webhook simulator | Это Rails-приложение | Admin → Simulator | Проверка нашего receiver/pipeline | Внешней доставкой Coinbase |

Механизмы совместимы как независимые тесты: например, один локальный запуск может
открыть Hosted sandbox, отдельно запросить testnet-монеты из Faucet и отдельно
прогнать simulator. Между ними **нет причинно-следственной связи**: успешный шаг в
одном контуре не делает успешным другой.

## 1. Hosted Onramp sandbox этого приложения

`ONRAMP_SANDBOX=true` меняет только host готового URL:

```text
https://pay-sandbox.coinbase.com/buy/select-asset?sessionToken=...
```

Session token по-прежнему выпускается сервером через v1
`POST https://api.developer.coinbase.com/onramp/v1/token`. В sandbox Coinbase
тестирует только Guest Checkout: `4242 4242 4242 4242` — success; другой
16-значный номер — decline; телефон — любой валидный US номер; verification code
— любые шесть цифр. Списания и on-chain отправки не происходит.

Официальная страница hosted sandbox отдельно говорит переключаться в production
для authenticated Coinbase user flow. Hosted overview сейчас содержит
дата-квалифицированное предупреждение о будущем Guest Checkout; из-за его формулировки
после указанной даты eligibility нужно подтверждать у Coinbase перед продуктовым обещанием.

**Allowlist:** `Wallets → Non-custodial Wallet → Clients` разрешает клиентский
доступ Wallet SDK/CORS и не проверяет `redirectUrl` Onramp. Официальный путь для
`redirectUrl` — `Payments → Onramp & Offramp → Domain Allowlist`; IP allowlist
Secret API Key — третья, независимая настройка. Quickstart показывает
`http://localhost:3000` как local `redirectUrl`, но Coinbase не описывает отдельный
Portal-экран именно для Hosted Sandbox. Поэтому не считаем изоляцию Live/Sandbox
allowlist подтверждённым фактом: при `Invalid returnTo param: domain not allowed.`
сверяем exact scheme/host/port `ONRAMP_APP_HOST` с entry в Payments и не лечим
ошибку Wallets → Clients или API-key IP allowlist. Полный runbook —
[INITIAL_SETUP.md](INITIAL_SETUP.md).

## 2. Headless sandbox — другой контракт

Headless Onramp — это v2 `Create Onramp Order API` для Apple Pay / Google Pay.
Приложение получает payment link и загружает его в webview/iframe; status событий
UI приходит через `postMessage`. Это не тот URL и не та модель, что hosted
`pay(.sandbox).coinbase.com` popup.

Для sandbox-order Coinbase требует префикс `sandbox-` у `partnerUserRef`.
Для local iframe/webview к ссылке добавляется:

```text
useApplePaySandbox=true     # Apple Pay
useGooglePaySandbox=true    # Google Pay
```

Такой заказ всегда заканчивается успехом и карта не списывается. Эти параметры
не нужно добавлять к hosted URL этого Rails-проекта: для него они не
документированы и не исправляют `returnTo` allowlist.

## 3. Testnet wallet и CDP Faucet

Faucet — отдельный продукт CDP Onchain Tools. Наш explicit development control
делает `POST https://api.cdp.coinbase.com/platform/v2/evm/faucet` и получает
`transactionHash`. Это настоящая транзакция в публичной тестовой сети, которую
видно в explorer; для EVM доступны Base Sepolia / Ethereum Sepolia (ETH, USDC,
EURC, cbBTC; Ethereum Hoodi — ETH).

Поэтому testnet-кошелёк можно использовать вместе с sandbox только для
параллельной проверки «адрес действительно принимает testnet funds». Hosted
sandbox не зачислит токены из тестовой покупки на этот адрес, а Faucet не
создаст запись Onramp или `onramp.transaction.*` webhook. Запрашивать faucet
следует только для адреса, приватным ключом которого владеет пользователь;
не для сгенерированной demo-заглушки.

## 4. Webhooks

Webhook-подписка относится к CDP project/environment и отправляет
`onramp.transaction.created`, `.updated`, `.success`, `.failed` на HTTPS
endpoint. `metadata.secret` из создания подписки — секрет проверки подписи.
Получатель обязан проверять подпись по raw body, дедуплицировать по delivery ID,
быстро отвечать 2xx и обрабатывать работу асинхронно. Для неполных flow нужен
Transaction Status API: в Headless документация прямо предупреждает, что
abandonment не даёт terminal failure webhook.

Официальная Onramp webhook-инструкция использует `cdp env live`; она не обещает,
что completed mock purchase из hosted sandbox создаст доставку. Поэтому у нас:

- **Simulator** тестирует только VerifySignature → store → job → upsert.
- **HTTPS tunnel + live subscription** тестирует Coinbase → receiver.
- **Transaction API** остаётся реконсиляцией, а redirect — только UX-навигацией.

Исходный demo Coinbase подтверждает это разделение: в нём есть server-side
`/api/session` для v1 token и `/api/apple-pay/order` для Headless v2; Apple route
ставит `sandbox-` и frontend добавляет `useApplePaySandbox=true` только для
localhost. В репозитории нет receiver route для `onramp.transaction.*`; demo
показывает polling transaction history, а не webhook implementation. Его код
полезен как пример wiring, но official docs остаются источником спецификации.

## Рекомендованный порядок проверки

1. Unit/WebMock и Admin → Simulator: JWT, подпись, idempotency.
2. Hosted sandbox: session token, popup/new tab, Guest Checkout UI и redirect.
3. Faucet: отдельно проверить адрес и testnet explorer.
4. Перед production: Live allowlist, HTTPS receiver, webhook subscription,
   мониторинг `isEnabled` и reconciliation через Transaction API.

## Источники

- [Hosted sandbox testing](https://docs.cdp.coinbase.com/onramp/additional-resources/sandbox-testing)
- [Hosted Onramp overview](https://docs.cdp.coinbase.com/onramp/coinbase-hosted-onramp/overview)
- [Headless Onramp testing](https://docs.cdp.coinbase.com/onramp/headless-onramp/overview)
- [Onramp & Offramp Webhooks](https://docs.cdp.coinbase.com/webhooks/onramp)
- [CDP Faucet: EVM test networks](https://docs.cdp.coinbase.com/api-reference/v2/rest-api/faucets/request-funds-on-evm-test-networks)
- [Coinbase web demo source](https://github.com/coinbase/onramp-demo-application)

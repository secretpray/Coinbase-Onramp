# Интеграция Coinbase Onramp в Cube

Практическое руководство по переносу обкатанного в этом репозитории флоу в
`/Users/secretpray/Documents/Projects/OctaSpace/Cube`. Основано на разборе кодовой базы Cube
(Rails 8.1.3, Ruby 3.4.8, PostgreSQL multi-database) и на том, что уже работает здесь.

---

## 1. Контекст Cube (что важно для интеграции)

| Аспект | Как устроено в Cube | Следствие для Onramp |
|---|---|---|
| Пользователь | Devise + 2FA, confirmable/trackable/omniauthable, `has_one :account`, `:user_profile`, `has_many :oauth_accounts` | Модель в тестовом приложении уже зеркалит — портируем сервисы/контроллеры почти без изменений |
| Кошелёк | `accounts.wallet` — депозитный адрес, **выдаётся внешним Octa-бэкендом** (`Octa::WalletService`, по `account.token`) | Onramp доступен только после генерации wallet; адрес НЕ редактируемый (в тестовом приложении был заглушкой) |
| Баланс | Ведёт **внешний блокчейн-индексер** (пишет `transactions`, обновляет `accounts.balance`); `DepositJob` лишь шлёт уведомление | **Начислять баланс локально нельзя.** Наша логика `credit_balance!` в Cube не портируется — отслеживаем только статус onramp-заказа; on-chain зачисление придёт от индексера |
| Транзакции | `transactions`: суммы в wei (decimal 64), `tx_type` (deposit…), `network` (octa/eth/bsc/base), `currency` (usdt/usdc) | Onramp-заказы — отдельная таблица `onramp_transactions` (Coinbase-поля), НЕ подменять chain-таблицу |
| Сети/токены пополнения | OCTA (chainId 800001) и USDT/USDC на eth/bsc/base (`blockchain_networks.js`) | Coinbase не знает ни OCTA, ни BSC → направляем пользователя только на **base/ethereum**, активы — USDC/ETH (USDT проверить через Buy Options при внедрении). Дальше зачисление — дело индексера, если он читает USDC на base/eth |
| HTTP | Faraday + net_http_persistent + retry, `app/services/http/`, Prometheus-метрики | `Coinbase::Client` переписать на их connection-хелперы (метрики получим бесплатно) |
| Сервисы | `ApplicationService.call → { status:, message: }`, `app/services/<domain>/` | Наши сервисы уже в этой конвенции (добавлен `data:` — кубовский хэш расширить одним ключом) |
| ENV | `CUBE_*` → `Rails.application.config.*` в `config/application.rb` | Ключи: `CUBE_CDP_API_KEY_ID/SECRET`, `CUBE_ONRAMP_WEBHOOK_SECRET`, `CUBE_ONRAMP_SANDBOX`; секреты продовые — в credentials |
| Джобы | ActiveJob default async, нет sidekiq/solid_queue; расписания — `whenever` (`config/schedule.rb`) | `ProcessWebhookEventJob` — async ок; `SyncTransactionsJob` → запись в `schedule.rb` вместо `recurring.yml` |
| БД | Multi-database: `primary`, `chat`, `analytics`; UUID, `pgcrypto` | Новые таблицы — в `primary` (`db/migrate`), UUID PK не обязателен (в кубовских биллинг-таблицах bigint) |
| Админ | Без админ-гема: `api/v1/admin/*` + tag `GamesDB Admin`, impersonation через `pretender` | Страницы логов/вебхуков делать в их support/admin-namespace под их gating, а не тащить наш `admin` boolean |
| UI | Tailwind v4 (CSS-first, `app/assets/tailwind/`), sprockets, shadcn SCSS-шимы, importmap + esbuild-бандл кошелька (Reown AppKit) | Кнопку «Buy with Coinbase» — в существующий top-up UI рядом с AppKit; тема берётся из `user_profile.theme` (уже есть) |
| Платежи | До Onramp — только on-chain переводы; платёжных провайдеров нет | Это первый fiat-канал: новые поверхности — KYC-ошибки Coinbase, chargeback-статусы, поддержка |

---

## 2. Точка внедрения в UX

Текущий top-up (`docs/TOPUP_BALANCE.md` в Cube): пользователь подключает MetaMask/WalletConnect
через Reown AppKit и шлёт крипту на `account.wallet`. Onramp добавляет **фиатный путь**:

1. Кнопка «Buy with card / Apple Pay (Coinbase)» в top-up секции.
2. Наш `OnrampController#create` выпускает session token для `account.wallet`
   (`blockchains: ["base", "ethereum"]`, `assets: ["USDC", "ETH"]`) и открывает виджет
   (popup — iframe запрещён; их AppKit-модалка не конфликтует).
3. `redirectUrl` → страница статуса в профиле (`/account/onramp/:id` — виджет сам по себе
   редирект молча игнорирует, пока домен не в allowlist CDP Portal).
4. Статус заказа — из наших `onramp_transactions` (вебхуки + sync). **Баланс и историю
   billing (`/profile/billing`) не трогаем**: зачисление покажет индексер, `DepositJob`
   уведомит — как и для обычных переводов.

---

## 3. Пошаговый план внедрения

1. **Конфиг.** `CUBE_CDP_API_KEY_ID/SECRET` (+`CUBE_ONRAMP_WEBHOOK_SECRET`,
  `CUBE_ONRAMP_SANDBOX`) через `config/application.rb` → `config.x.onramp` (паттерн из этого
  репо, `config/initializers/onramp.rb`). Продовые значения — credentials, dev — ENV.
2. **Сервисы.** Скопировать `app/services/coinbase/` и `app/services/webhooks/`:
   - `JwtGenerator` — без изменений (gem `jwt ~> 3.1` + `jwt-eddsa` + `ed25519` в Gemfile);
   - `Client` — переложить на `app/services/http/` (persistent connection, retry, Prometheus);
     логирование `ApiLog` оставить (полезно для поддержки);
   - `CreateSessionToken`, `BuildOnrampUrl`, `GetBuyOptions/Quote`,
     `SyncUserTransactions`, `SyncAllTransactions`, `TransactionAttributes`,
     `AttributeTransaction` — как есть;
   - `Webhooks::VerifySignature` — как есть; `ProcessEvent` — **убрать `credit_balance!`**,
     оставить upsert + (опционально) вызов уведомления «оплата принята Coinbase, ожидаем
     on-chain зачисление».
3. **Модели/миграции (в `primary`).** `onramp_transactions`, `onramp_sessions`,
   `webhook_events`, `api_logs` — миграции из этого репо с поправкой на их стиль
   (references на `users`, без FK к `accounts`? — в Cube `account_id` уместен: user.account
   1:1). Убрать `balance_credited`/`sandbox`? — `sandbox` оставить (полезно на stage),
   `balance_credited` удалить.
4. **Контроллеры/роуты.** В их конвенциях: `namespace :onramp` или в `profile/`
   (`path: :account`): `POST /account/onramp` (create), `GET /account/onramp/return`,
   `GET /account/onramp/transactions`; `POST /webhooks/coinbase` — отдельно, skip CSRF.
   Всё за `authenticate_user!` (требование Coinbase — session token только авторизованным).
5. **UI.** Форма суммы/актива (или сразу пресеты $25/$50/$100), quote-превью по кнопке,
   popup-открытие (Stimulus-контроллер из этого репо), страница статуса с polling —
   Turbo-фреймы уже в стеке. Для всех выпадающих полей использовать их `listbox_controller`:
   видимый ARIA-listbox и скрытый native `<select>` как носитель значения. Тема по умолчанию —
   system, с явным выбором light/dark в `user_profile.theme`. Локализацию вести так же, как
   в Cube: `en`, `de`, `it`, `uk`, переключатель для гостя и пользователя; `en` является
   default locale, `ru` не включать в доступные локали.
6. **Вебхук-подписка.** Через CDP CLI на stage/prod URL (команды — в README этого репо и в
   `ONRAMP_ARCHITECTURE.md` §8). Secret → credentials. В `schedule.rb` добавить отдельную
   проверку статуса подписки (`isEnabled`) и алерт: Coinbase может отключить её после ошибок
   доставки; эта внешняя проверка не заменяется обработчиком входящих вебхуков.
7. **Тесты.** Портировать `test/services/{coinbase,webhooks}` и контроллерный тест:
   JWT claims, подписи v1/replay, идемпотентность ProcessEvent, дедупликация доставок и
   монотонность терминальных статусов.
   В Cube minitest + mocha; webmock добавить в `:test` (или стабать `Faraday` через mocha —
   но webmock честнее).
8. **Пилот.** `CUBE_ONRAMP_SANDBOX=true` на stage проверяет только Hosted Guest Checkout
   sandbox (pay-sandbox, карта 4242…). Отдельно проверить Faucet на контролируемом testnet
   адресе и Live webhook через публичный HTTPS receiver; эти тесты не заменяют друг друга.
   Затем trial mode на проде с внутренним whitelist пользователей (feature flag в
   `users.extra` — store_accessor уже есть), затем onboarding-форма на полный доступ.

---

## 4. Тонкости и грабли (по опыту этого полигона)

1. **Guest Checkout.** Hosted Sandbox документирует его для тестирования, а current
   Coinbase-hosted overview содержит дата-квалифицированное предупреждение о его будущем.
   Не обещать его пользователям без сверки onboarding и актуальных Config/Options для
   целевого региона.
2. **Кошелёк должен существовать до onramp.** В Cube wallet создаётся вручную/лениво
   (кнопка в `accounts#wallet`). Гейтить кнопку onramp: нет `account.wallet` → предложить
   сгенерировать (их существующий флоу).
3. **Сети.** В session token класть только `["base", "ethereum"]`: BSC Coinbase не
   поддерживает, OCTA — тем более. Иначе пользователь купит USDC в сети, которую индексер
   не читает, и деньги «зависнут» на депозитном адресе (спасать — только ручной вывод).
   Актуальный список сетей/активов брать из `GetBuyOptions` на этапе внедрения.
4. **`clientIp`.** За Cloudflare/прокси убедиться, что `request.remote_ip` — реальный клиент
   (trusted proxies в `config/environments/production.rb`), сырой `X-Forwarded-For` —
   запрещён доками. На localhost `request.remote_ip` приватный (`::1`/`127.0.0.1`) — Coinbase
   отвечает `400 private IP addresses are not allowed`, и это ломает именно session token
   (`buy/quote` `clientIp` не требует). В этом полигоне добавлен dev-only
   `ONRAMP_DEV_CLIENT_IP=192.0.2.1` — официальный local placeholder из Quickstart (см.
   `app/controllers/onramp_controller.rb#effective_client_ip`, `Rails.env.development?`-guard,
   оверрайд физически невозможен вне dev) — стоит перенести тот же паттерн в Cube, если там
   будет своя локальная разработка против настоящего CDP API. Это не IP allowlist Secret API Key.
5. **`redirectUrl` Domain Allowlist — отдельная и не менее болезненная грабля.** Домен из
   `redirectUrl` добавляется в CDP Portal → Payments → Onramp & Offramp; это не Wallets →
   Clients и не IP allowlist Secret API Key. Quickstart показывает localhost как local
   `redirectUrl`, но отдельный Hosted Sandbox Portal-экран официально не описан. Если виджет
   открывает `Invalid returnTo param: domain not allowed.`, сначала сверять exact origin
   `ONRAMP_APP_HOST` с entry в Payments, а не менять IP ограничения ключа.
6. **Raw body для подписи.** В Cube толстый middleware-стек (rack-cors, doorkeeper, MQTT не
   в счёт): HMAC считать только по `request.raw_post` в контроллере вебхука — не по
   `params`/пересериализованному JSON.
7. **Идемпотентность.** Дедупликация `WebhookEvent` по `X-Hook0-Id` + upsert по
   `transactionId`; невалидную подпись отвечать 400 и не сохранять. Терминальное состояние
   транзакции не должно откатываться поздней доставкой.
8. **Суммы.** У Coinbase деньги — строки с переменной точностью → `BigDecimal`, не float
   (в их `WalletHelper` wei-математика — другая школа, не смешивать: onramp-суммы это фиат/
   крипта с плавающей точкой, не wei).
9. **partnerUserRef.** Формат `u<user.id>-<rand>` (< 50 chars), хранить в `onramp_sessions` —
   иначе Transaction Status API и атрибуция вебхуков не работают. Ref — псевдоним, не PII.
10. **Rate limits.** Buy quote 10 rps — в Cube трафик выше: котировки только по явному действию
   (кнопка), кэшировать config/options; при росте — v2 Sessions (один вызов вместо token+URL).
11. **Sandbox-флаг в данных.** Stage-покупки помечать `sandbox=true` в `onramp_transactions`,
    чтобы статистика/поддержка не смешивала их с реальными (уже заложено в модель).
12. **Админка/поддержка.** Страницы API-логов и вебхук-событий (как здесь) сильно удешевляют
    саппорт («где моя покупка?»). В Cube их делать под их admin-gating; impersonation через
    `pretender` совместима.
13. **Мониторинг.** Их Prometheus: метрики по `ApiLog` (ошибки CDP, latency), по webhook
    delivery (invalid signature spikes = атака или ротация секрета), по `in_progress` старше
    N часов (abandonment/зависшие).

---

## 5. Чек-лист

**Stage**
- [ ] `CUBE_ONRAMP_SANDBOX=true`, ключи CDP в stage-credentials
- [ ] Миграции в `primary`, модели/сервисы/контроллеры портированы, тесты зелёные
- [ ] Кнопка в top-up UI, popup-виджет, sandbox-карта 4242… → success в `onramp_transactions`
- [ ] Вебхук-подписка на stage-туннель/домен; события видны в админке; reprocess работает
- [ ] Симулятор (перенести!) — прогон без Coinbase

**Prod**
- [ ] Onboarding-форма на снятие trial-лимитов подана
- [ ] `redirectUrl`-домены в allowlist CDP Portal (+ display name)
- [ ] `CUBE_ONRAMP_SANDBOX=false`, секреты в credentials, подписка на prod URL, мониторинг `isEnabled`
- [ ] Feature flag / постепенный rollout, дашборды метрик, алерты на failed-всплески
- [ ] Регламент саппорта: где смотреть ApiLog/WebhookEvent/OnrampTransaction, эскалация в Coinbase

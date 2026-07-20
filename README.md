# Onramp — Coinbase Onramp playground

A Rails 8 test application for the full **Coinbase Onramp** (fiat → crypto) integration,
built as a rehearsal for embedding the same flow into **Cube**
(`/Users/secretpray/Documents/Projects/OctaSpace/Cube`). The domain model deliberately
mirrors Cube (`User` → `Account` / `UserProfile` / `OauthAccount`) so the code ports over
with minimal changes.

Implements the [Coinbase-hosted Onramp](https://docs.cdp.coinbase.com/onramp/introduction/welcome)
flow end to end: EdDSA JWT auth, session tokens, hosted widget URL, webhooks with HMAC
signature verification, transaction sync APIs, API/webhook logging, stats and a built-in
webhook simulator for local testing without a CDP subscription.

## Stack

- Rails 8.1, Ruby 3.4, PostgreSQL, importmap, Stimulus, Turbo
- Tailwind CSS v4 (CSS-first config), shadcn/ui-style components, English default plus German,
  Italian and Ukrainian localization, system theme by default
  with explicit light/dark choices, and Cube-style custom listboxes over hidden native selects
- Devise (confirmable/trackable/omniauthable), pagy 43, groupdate + chartkick
- `jwt` 3.x + `jwt-eddsa` + `ed25519` for CDP API authentication
- Faraday as the single HTTP transport (Coinbase API client + webhook simulator)
- solid_queue (incl. recurring transaction sync), minitest + webmock + mocha

## Setup

Полный проверенный сценарий, включая CDP Secret API Key, IP allowlist, `clientIp`,
Domain Allowlist и различия Hosted Sandbox/Live — в
[docs/INITIAL_SETUP.md](docs/INITIAL_SETUP.md). Коротко: IP allowlist ключа и
Domain Allowlist `redirectUrl` — две независимые настройки.

```bash
cp .env.example .env   # then fill in real values
bin/setup --skip-server # bundle install + db:prepare
bin/dev                 # puma + tailwind watcher (foreman)
```

The first registered user becomes `admin` (admin menu: API logs, webhook events, simulator,
global stats). Devise confirmation emails open via `letter_opener` in development.

## Configuration (`.env`, all `ONRAMP_*`)

| Variable | Purpose |
|---|---|
| `ONRAMP_CDP_API_KEY_ID` | CDP **Secret API Key** id (UUID) — CDP Portal → API Keys |
| `ONRAMP_CDP_API_KEY_SECRET` | Key secret: base64 of 64 bytes (32-byte seed ‖ public key), Ed25519 |
| Secret API Key IP allowlist | Portal setting, not ENV. Optional for local development (`Opt-out of IP allowlisting`); if enabled, list the backend's public egress IP/CIDR, never localhost, browser IP or `ONRAMP_DEV_CLIENT_IP`. |
| `ONRAMP_WEBHOOK_SECRET` | `metadata.secret` from the webhook subscription (any string works with the local simulator) |
| `ONRAMP_SANDBOX` | Hosted Onramp only: `true` → Guest Checkout sandbox on `pay-sandbox.coinbase.com`; `false` → live `pay.coinbase.com`. It is not the Headless v2 sandbox protocol and does not fund testnet assets. |
| `ONRAMP_TESTNET_FAUCET` | Enables the explicit CDP Faucet control in Rails development (default `true` there); hard-disabled outside development |
| `ONRAMP_DEV_CLIENT_IP` | Dev-only `clientIp` override for Session Token. localhost resolves to private/loopback and Coinbase rejects it; use the Quickstart local placeholder `192.0.2.1` (or a valid public IP) only in development. This is unrelated to the Secret API Key IP allowlist and is ignored outside development. |
| `ONRAMP_DEFAULT_BLOCKCHAINS` / `ONRAMP_DEFAULT_ASSETS` | Product policy for networks/assets offered in the session token. Cube defaults to `base` / `USDC`; leave either value empty only to fall back to Coinbase Buy Config/Buy Options. |
| `ONRAMP_DEFAULT_FIAT_CURRENCY` / `ONRAMP_DEFAULT_COUNTRY` | Defaults for the top-up form and quotes |
| `ONRAMP_DEFAULT_SUBDIVISION` | State/province for Buy Options and Quote; required for US quotes, e.g. `CA` |
| `ONRAMP_APP_HOST` | Used to build the widget `redirectUrl`. Add this exact origin in CDP Portal → Payments → Onramp & Offramp → Domain Allowlist when required; Wallets → Clients and API-key IP allowlist are unrelated. Coinbase documents production-domain allowlisting but not a separate Hosted Sandbox Portal screen; see the setup guide for localhost diagnosis. |
| `ONRAMP_GOOGLE_OAUTH2_*` / `ONRAMP_GITHUB_*` | Optional OAuth sign-in (buttons appear only when set) |
| `ACTIVE_RECORD_ENCRYPTION_*` | `bin/rails db:encryption:init` — for `OauthAccount` token encryption |

The app boots fine **without** CDP keys: pages show a "not configured" state and the
webhook simulator keeps the whole pipeline testable.

## How the flow works

1. `POST /onramp` → `Coinbase::CreateSessionToken` — `POST api.developer.coinbase.com/onramp/v1/token`
   with the account wallet, selected asset/network and the real client IP (`request.remote_ip`,
   never raw `X-Forwarded-For`). Production is blocked for the generated demo wallet: replace it
   with an address you control first. Every call is logged in `ApiLog` with token fields redacted.
2. `Coinbase::BuildOnrampUrl` builds the hosted widget URL
   (`pay.coinbase.com/buy/select-asset`, sandbox: `pay-sandbox.coinbase.com`) with
   `sessionToken`, `partnerUserRef` (`u<user.id>-<rand>`, < 50 chars — required later by the
   Transaction Status API), `redirectUrl`, presets (`defaultAsset`, `defaultNetwork`,
   `presetFiatAmount`, `fiatCurrency`, `defaultPaymentMethod`).
3. The widget opens in a **popup** (it cannot be iframed). After payment the user returns to
   `/onramp/return?partner_user_ref=...`, which polls only the transaction for that session.
4. Coinbase delivers `onramp.transaction.{created,updated,success,failed}` to
   `POST /webhooks/coinbase`. The controller stores every delivery in `WebhookEvent`
   (idempotent on the `X-Hook0-Id` header), verifies the current `v1` `X-Hook0-Signature` HMAC
   **against the raw body and signed headers**, rejects invalid deliveries with 400 and processes valid events asynchronously
   (`ProcessWebhookEventJob` → `Webhooks::ProcessEvent`).
5. Processing upserts `OnrampTransaction` (idempotent on Coinbase `transactionId`, handles
   monotonic status transitions) and credits the account **demo balance** exactly once on success
   only when Coinbase supplied `payment_total_usd`; a EUR/GBP total is never treated as USD.
6. Fallbacks for missed webhooks (Coinbase sends no terminal event on abandonment):
   "Sync" buttons (`GET /onramp/v1/buy/user/{ref}/transactions`), admin-wide history sync
   (`GET /onramp/v1/buy/transactions`) and a recurring `SyncTransactionsJob`
   (`config/recurring.yml`, every 15 min). The global poller stores a durable watermark and
   overlaps one day, so it remains idempotent without re-reading the full history on every run.

## Four independent testing mechanisms

They can be used in one development environment, but they do not replace or
activate one another. See the fuller [environment-boundaries guide](docs/ONRAMP_ENVIRONMENTS.md).

| Mechanism | What it tests | What it cannot prove |
|---|---|---|
| Hosted sandbox (`ONRAMP_SANDBOX=true`) | Coinbase-hosted **Guest Checkout** UX and session-token handoff | A live payment, a Coinbase-account flow, or any on-chain delivery |
| Headless v2 sandbox | Apple Pay/Google Pay order UI in a webview/iframe | Hosted-widget behaviour; it is a different API and protocol |
| CDP Faucet | A real transaction to a real public testnet address | A fiat purchase, KYC, or the Coinbase-hosted widget |
| Webhook simulator | This app's signature, queue and idempotency pipeline | A delivery from Coinbase to a public HTTPS receiver |

### Hosted sandbox

With `ONRAMP_SANDBOX=true` the app opens `pay-sandbox.coinbase.com`. This is
the **Hosted Onramp Guest Checkout** sandbox, not a general CDP Sandbox account
and not an EVM testnet. Coinbase documents: card `4242 4242 4242 4242` simulates
success; another 16-digit card simulates decline; use a valid US phone, any
valid email/name/US billing address, and any six-digit verification code. It
does not charge a card or send an on-chain transfer.

The hosted-sandbox guide says that authenticated Coinbase user flows are tested
in production. The current hosted overview contains a date-qualified Guest
Checkout deprecation notice; confirm current onboarding eligibility directly
with Coinbase before making a product commitment about guest/card checkout.

### Headless v2 sandbox is separate

Do **not** copy Headless flags into this app's hosted URL. Headless v2 creates
an order, then loads a payment link in a webview/iframe. Its sandbox contract
is `partnerUserRef` beginning with `sandbox-`, plus
`useApplePaySandbox=true` or `useGooglePaySandbox=true` for local embedding.
This demo is v1 Coinbase-hosted Onramp, so those values are deliberately absent.

### Real on-chain testnet funding

The Onramp sandbox simulates the payment flow. It does **not** deliver test coins to the
destination wallet. In local development this app therefore offers a separate, explicit
**Fund a testnet wallet** control on the Top up page. It calls the
[CDP Faucet API](https://docs.cdp.coinbase.com/api-reference/v2/rest-api/faucets/request-funds-on-evm-test-networks)
with the same server-side CDP key used by Onramp and shows the returned transaction in the
matching testnet explorer.

- Supported networks: `base-sepolia`, `ethereum-sepolia`; supported tokens: `eth`, `usdc`,
  `eurc`, `cbbtc`.
- The action is deliberately visible and confirmed, not coupled automatically to a simulated
  purchase. It refuses generated placeholder wallets because those have no private key.
- The control requires a user-supplied wallet and CDP keys, is controlled by
  `ONRAMP_TESTNET_FAUCET=true`, and is hard-disabled outside `Rails.env.development?`.
- CDP applies rolling 24-hour limits to both the CDP user and address: ETH 0.0001/request,
  0.1/day; USDC/EURC 1/request, 10/day; cbBTC 0.0001/request, 0.001/day. A 429 should be
  treated as a normal quota response, not retried. The faucet client deliberately makes no
  automatic retry for this request.

This gives development two distinct, honest signals: the sandbox widget validates the payment
UX, while the faucet validates that the selected address can receive a real Base/Ethereum
Sepolia transaction. A faucet transaction is not an Onramp transaction: it does not cause an
`onramp.transaction.*` webhook and must never be coupled to a sandbox "success" result.

**Webhook simulator** (Admin → Simulator): builds a docs-shaped payload, signs it with
`ONRAMP_WEBHOOK_SECRET` using the current v1 scheme and `X-Hook0-Id`, then POSTs it to your own endpoint. It exercises
verify → store → process → balance credit without a tunnel or subscription. SUCCESS/FAILED
simulations reuse the user's latest in-progress transaction to test status transitions.

## Webhooks: simulator, sandbox and live

The built-in simulator is intentionally local: it creates a correctly signed
payload and proves this Rails receiver, but it is not a Coinbase delivery.
Coinbase's Onramp webhook documentation shows subscriptions in the **Live** CDP
environment. It does not promise webhook delivery for a hosted-sandbox mock
purchase, so sandbox success must not be used as evidence that a webhook
subscription works. To prove the provider boundary, expose the receiver through
an HTTPS tunnel and use a live eligible flow (without completing a payment when
only testing page initialization is desired).

## Live Onramp webhooks

```bash
npm install -g @coinbase/cdp-cli
cdp env live --key-file ./cdp_api_key.json

cdp data webhooks subscriptions create \
  description="Onramp transaction status webhook" \
  'eventTypes:=["onramp.transaction.created","onramp.transaction.updated","onramp.transaction.success","onramp.transaction.failed"]' \
  target.url=https://<your-tunnel-or-host>/webhooks/coinbase \
  target.method=POST 'labels:={}' isEnabled:=true
```

Store `metadata.secret` from the response as `ONRAMP_WEBHOOK_SECRET`. Locally, point
`target.url` at an ngrok/localtunnel address. Subscriptions get auto-disabled on sustained
delivery failures: monitor their `isEnabled` status through CDP CLI/API and alert on a disabled
subscription; the local event list only shows deliveries that have already reached the app.

## Architecture map (what to port to Cube)

- `app/services/coinbase/` — `JwtGenerator` (EdDSA per CDP docs: `kid`+`nonce` header,
  120 s `uri`-bound tokens), `Client` (Faraday + retry + `ApiLog`), `CreateSessionToken`,
  `BuildOnrampUrl`, `GetBuyOptions` (1 h cache), `GetBuyQuote`,
  `SyncUserTransactions` / `SyncAllTransactions`, `TransactionAttributes` (normalizes the
  camelCase webhook and snake_case API shapes), `AttributeTransaction`.
- `app/services/webhooks/` — `VerifySignature` (`t=...,h=...,v1=...`; v1 signs the headers
  listed in `h`, 5-min replay window, timing-safe compare), `ProcessEvent`, `SimulateEvent`
  (local testing).
- `app/models/` — `OnrampTransaction` (idempotent upsert + once-only `credit_balance!`),
  `OnrampSession` (minted tokens, links transactions via `partner_user_ref`),
  `WebhookEvent` (deliveries, idempotency, reprocess), `ApiLog` (outgoing API audit).
- Cube porting notes: in Cube the credited balance is maintained by the external indexer —
  port only the Onramp session/URL layer + transaction tracking; `account.wallet` there is
  assigned by the Octa backend. Here a generated placeholder works only in sandbox; real purchases
  require a user-supplied address and the session snapshots it for later verification.

## Production notes (from the CDP docs)

- New integrations start in **trial mode** (purchase limits); full access:
  `https://support.cdp.coinbase.com/onramp-onboarding`.
- Production `redirectUrl` domains must be allowlisted in CDP Portal → Payments → Onramp &
  Offramp, otherwise the redirect is silently ignored. This is distinct from Wallet SDK
  client-domain configuration and Secret API Key IP allowlisting. Coinbase does not document a
  separate Hosted Sandbox allowlist screen; diagnose the exact `ONRAMP_APP_HOST` as described
  in [the setup guide](docs/INITIAL_SETUP.md).
- Endpoints that mint session tokens must require your own auth (here: Devise) and must not
  send permissive CORS headers.
- Coinbase's hosted overview contains a date-qualified Guest Checkout deprecation notice.
  Confirm current capabilities and onboarding status before making a product promise.
- Rate limits: Buy Quote 10 rps per app; v2 platform API 500 writes / 600 reads per 10 s.

## Tests

```bash
bin/rails test          # models, services (webmock), webhook signature + pipeline
bundle exec rubocop
```

Coverage includes: EdDSA JWT claims/headers, v1 signature verification (including replay and
tampering), selected asset/network Session Token, generated-wallet production block, idempotent
and monotonic webhook processing, once-only balance crediting, scoped return status, API pagination,
and payload normalization for both Coinbase shapes.

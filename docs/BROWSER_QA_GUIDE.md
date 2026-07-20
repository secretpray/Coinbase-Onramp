# Browser QA: Onramp sandbox, CDP Faucet, toast и confirm

Это руководство проверяет пользовательский путь в браузере. Оно не заменяет `bin/rails test`: цель здесь другая, увидеть интеграции, анимации и фактическую testnet-транзакцию так, как их увидит разработчик.

## Что будет проверено

| Возможность | Признак успеха |
|---|---|
| Sandbox Onramp | Открывается тестовый Coinbase-виджет, не реальная оплата |
| CDP Faucet | Возвращается transaction hash и он виден в testnet explorer |
| Защита адреса | Сгенерированный demo-адрес не может получить средства из крана |
| Confirm | Перед запросом появляется кастомная модалка, отмена не создаёт API-вызов |
| Toast | Уведомление появляется справа снизу, исчезает самостоятельно, ссылка ведёт в explorer |
| Webhook Simulator | Локальный pipeline создаёт и обрабатывает событие без внешней доставки |

## 1. Подготовить локальную среду

Нужны Ruby `3.4.8`, PostgreSQL и CDP **Secret API Key**. Faucet использует тот же key id и secret, что Onramp. Для реальной проверки крана потребуется EVM-адрес, приватный ключ которого вы контролируете. Никогда не используйте для этого production-кошелёк. Полная первичная настройка — в [INITIAL_SETUP.md](INITIAL_SETUP.md).

В корне проекта выполните:

```bash
cp .env.example .env
bin/setup --skip-server
bin/dev
```

`bin/setup --skip-server` устанавливает зависимости и подготавливает базу. `bin/dev` запускает Rails и наблюдатель Tailwind. Откройте [http://localhost:3000](http://localhost:3000).

В `.env` задайте минимум:

```dotenv
ONRAMP_SANDBOX=true
ONRAMP_TESTNET_FAUCET=true
ONRAMP_CDP_API_KEY_ID=<ваш CDP Secret API Key id>
ONRAMP_CDP_API_KEY_SECRET=<ваш CDP Secret API Key secret>
ONRAMP_WEBHOOK_SECRET=local-qa-secret
ONRAMP_APP_HOST=http://localhost:3000
ONRAMP_DEV_CLIENT_IP=192.0.2.1
```

После изменения `.env` перезапустите `bin/dev`. Без CDP-ключей Sandbox/Faucet действия будут недоступны, но Webhook Simulator всё ещё можно проверить.

`ONRAMP_DEV_CLIENT_IP` нужен отдельно от остальных ключей: без него шаг 3 (Sandbox Onramp)
упадёт с `400 private IP addresses are not allowed` ещё до открытия виджета — Coinbase
отклоняет `clientIp`, если на localhost он резолвится в `::1`/`127.0.0.1`. Действует только в
`Rails.env.development?`; на Get quote не влияет (там `clientIp` не отправляется вовсе).
Это **не** IP allowlist Secret API Key. Для local development в Portal достаточно выбрать
`Opt-out of IP allowlisting`; если allowlist ключа включён, ему нужен публичный outgoing IP
Rails-процесса, а не `192.0.2.1` и не `localhost`.

Отдельно, **вне `.env`**: `ONRAMP_APP_HOST` — это `redirectUrl`. Его Domain Allowlist находится
в CDP Portal → Payments → Onramp & Offramp и не связан с IP allowlist ключа или Wallets →
Clients. Coinbase Quickstart показывает `http://localhost:3000` как local `redirectUrl`; если
Hosted UI выводит `Invalid returnTo param: domain not allowed.`, сверяйте точные scheme/host/port
с entry в Payments. Отдельный Hosted Sandbox экран Portal официально не описан — не подменяйте
диагностику настройкой API key IP list.

## 2. Войти и подготовить безопасный адрес

1. На стартовой странице зарегистрируйте новый аккаунт. Первый зарегистрированный пользователь становится admin.
2. Подтвердите адрес email. В development письмо открывает `letter_opener`; если окно не появилось, воспользуйтесь страницей повторной отправки confirmation instructions.
3. Откройте **Profile / Account** и замените автоматически созданный demo-адрес на адрес вашего Base Sepolia или Ethereum Sepolia кошелька.
4. Убедитесь, что в поле указан полный адрес `0x` + 40 шестнадцатеричных символов. Не вставляйте адрес, от которого у вас нет ключа.

Это важный шаг: demo-адрес намеренно не имеет приватного ключа. Приложение не разрешит направить туда реальные testnet-токены.

## 3. Проверить Sandbox Onramp

1. Откройте **Top up**. Если `ONRAMP_DEV_CLIENT_IP` не задан, на странице сразу виден баннер об этом — задайте переменную и перезапустите `bin/dev` перед следующим шагом, иначе шаг 3 упадёт.
2. Убедитесь, что показано сообщение о sandbox и адрес виджета относится к `pay-sandbox.coinbase.com`.
3. Выберите поддерживаемый актив и сеть, затем нажмите **Continue to Coinbase**.
   - Если вместо виджета вернулись на ту же страницу с алертом `Coinbase API error (400): InvalidRequest: private IP addresses are not allowed` — это `ONRAMP_DEV_CLIENT_IP` не задан или содержит невалидный/приватный IP; проверьте **Admin → API logs → session_token**, там будет тот же текст.
   - Если открывшееся окно (попап или новая вкладка) показывает `Invalid returnTo param: domain not allowed.` вместо формы покупки — это проверка `redirectUrl`: сверяйте exact `ONRAMP_APP_HOST` с Domain Allowlist в Payments (см. раздел 1). Это не IP allowlist ключа и не Wallets → Clients. Ошибка приходит от самого Coinbase, не от нашего приложения, и в API logs её не будет: она возникает уже внутри hosted-виджета, после того как session token был выдан успешно.
4. В открывшемся окне Coinbase используйте карту `4242 4242 4242 4242`, будущий срок, произвольный CVC и любой шестизначный код SMS.
5. Вернитесь в приложение и проверьте, что страница статуса привязана к этой сессии.

Этот сценарий проверяет пользовательский флоу, session token и sandbox-поведение. Он не отправляет тестовые активы в блокчейн и не является проверкой Faucet.

## 4. Проверить confirm и CDP Faucet

1. На той же странице **Top up** найдите блок **Fund a testnet wallet**.
2. Оставьте `Base Sepolia` и выберите, например, `ETH` или `USDC`.
3. Нажмите **Request test funds**. Должна открыться фирменная модалка подтверждения, без нативного диалога браузера.
4. Нажмите **Cancel**. Откройте **Admin → API logs**: новой записи `faucet` быть не должно.
5. Повторите действие и подтвердите его. Это создаст реальную, но малую testnet-транзакцию на выбранный адрес.
6. Дождитесь toast-уведомления в правом нижнем углу. Оно должно войти с короткой анимацией, автоматически исчезнуть примерно через пять секунд и содержать ссылку **View transaction**.
7. Откройте ссылку. Для Base Sepolia это `sepolia.basescan.org`, для Ethereum Sepolia это `sepolia.etherscan.io`. Transaction hash в explorer должен совпасть с hash из **Admin → API logs**.

При ответе `429` не повторяйте запрос многократно. Это ожидаемое ограничение CDP Faucet: лимиты считаются в rolling 24-hour окне по CDP-пользователю и адресу. ETH выдаётся по 0.0001 за запрос, USDC/EURC по 1, cbBTC по 0.0001.

## 5. Проверить защитные состояния

1. Временно верните demo-адрес или используйте новый аккаунт с автоматически созданным адресом. В блоке Faucet кнопка должна быть disabled с подсказкой заменить кошелёк.
2. В `.env` установите `ONRAMP_TESTNET_FAUCET=false`, перезапустите `bin/dev` и обновите страницу. Блок Faucet не должен отображаться.
3. Выполните тот же эксперимент с production-окружением только в изолированной среде: блок также не должен появляться. Код намеренно не включает faucet за пределами Rails development.

Верните корректный user-supplied testnet-адрес и `ONRAMP_TESTNET_FAUCET=true` перед продолжением QA.

## 6. Проверить Webhook Simulator и наблюдаемость

1. Откройте **Admin → Simulator**.
2. Отправьте сначала событие `created`, затем `success` для текущего пользователя.
3. В **Admin → Webhook events** убедитесь, что доставка имеет корректную подпись и обработана.
4. В **Transactions** проверьте связанный статус и в **Dashboard** проверьте demo ledger balance.
5. В **Admin → API logs** отфильтруйте `faucet` и убедитесь, что request/response записаны, но секреты и токены не раскрыты.

Simulator проверяет наш receiver и учёт. Faucet проверяет получение testnet-актива. Это два независимых теста; успех одного не делает другой лишним.

## 7. Короткий визуальный и доступностный чеклист

- Проверить Top up в светлой и тёмной теме, а также при ширине окна около 390 px и desktop-ширине.
- Убедиться, что toast не перекрывает основную кнопку, а несколько сообщений располагаются стопкой снизу справа.
- Открыть confirm только клавиатурой: фокус должен оказаться на кнопке подтверждения; `Tab` должен давать видимый focus ring.
- Отменить confirm клавишей `Escape` или кликом по подложке, затем убедиться в отсутствии запроса `faucet` в API logs.
- Проверить, что ссылка explorer открывается в новой вкладке и не выводит из приложения.

## Результат QA

Сохраните для отчёта: выбранную сеть и токен, адрес тестового кошелька в сокращённом виде, transaction hash, ссылку explorer, screenshot toast/confirm и статус Webhook Simulator. Секрет API Key, session token и полный приватный ключ в отчёт не включайте.

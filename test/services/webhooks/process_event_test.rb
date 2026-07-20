# frozen_string_literal: true

require "test_helper"

class Webhooks::ProcessEventTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @session = onramp_sessions(:one) # partner_user_ref: u1-testref1, sandbox: true
  end

  def build_event(payload_overrides = {}, signature_valid: true)
    WebhookEvent.create!(
      event_id: SecureRandom.uuid,
      event_type: payload_overrides["eventType"] || "onramp.transaction.success",
      payload: {
        "eventType" => "onramp.transaction.success",
        "transactionId" => SecureRandom.uuid,
        "status" => "ONRAMP_TRANSACTION_STATUS_SUCCESS",
        "partnerUserRef" => @session.partner_user_ref,
        "walletAddress" => @user.account.wallet,
        "purchaseCurrency" => "USDC",
        "purchaseNetwork" => "base",
        "purchaseAmount" => { "currency" => "USDC", "value" => "96.15" },
        "paymentSubtotal" => { "currency" => "USD", "value" => "96.15" },
        "paymentTotal" => { "currency" => "USD", "value" => "100" },
        "paymentTotalUsd" => { "currency" => "USD", "value" => "100" },
        "coinbaseFee" => { "currency" => "USD", "value" => "3.66" },
        "networkFee" => { "currency" => "USD", "value" => "0.19" },
        "exchangeRate" => { "currency" => "USDC", "value" => "1" },
        "paymentMethod" => "CARD",
        "country" => "US",
        "userType" => "USER_TYPE_GUEST",
        "userId" => "abc123",
        "txHash" => "0xdeadbeef",
        "createdAt" => 2.minutes.ago.iso8601,
        "completedAt" => Time.current.iso8601
      }.merge(payload_overrides),
      signature_valid: signature_valid,
      received_at: Time.current
    )
  end

  test "creates the transaction, attributes it and credits the balance once" do
    event = build_event
    account = @user.account
    before = account.balance

    result = Webhooks::ProcessEvent.call(webhook_event: event)

    assert_equal :ok, result[:status]
    tx = result[:data]
    assert tx.persisted?
    assert_equal @user, tx.user
    assert_equal account, tx.account
    assert tx.success?
    assert tx.sandbox?
    assert_equal "0xdeadbeef", tx.tx_hash
    assert_equal BigDecimal("100"), tx.payment_total_usd

    event.reload
    assert event.processed?
    assert_equal tx, event.onramp_transaction

    assert_equal before + BigDecimal("100"), account.reload.balance
    assert tx.reload.balance_credited?

    # Reprocessing the same event must not double-credit.
    event.update!(processed: false)
    Webhooks::ProcessEvent.call(webhook_event: event)
    assert_equal before + BigDecimal("100"), account.reload.balance
  end

  test "upserts on repeated transaction_id (status transition)" do
    event1 = build_event({ "eventType" => "onramp.transaction.created",
                           "status" => "ONRAMP_TRANSACTION_STATUS_IN_PROGRESS" })
    tx1 = Webhooks::ProcessEvent.call(webhook_event: event1)[:data]
    assert tx1.in_progress?

    event2 = build_event({ "transactionId" => tx1.transaction_id })
    tx2 = Webhooks::ProcessEvent.call(webhook_event: event2)[:data]

    assert_equal tx1.id, tx2.id
    assert tx2.success?
  end

  test "records an error for unknown partner_user_ref" do
    event = build_event({ "partnerUserRef" => "nobody" })

    result = Webhooks::ProcessEvent.call(webhook_event: event)

    assert_equal :error, result[:status]
    assert_not event.reload.processed?
    assert_includes event.processing_error, "Unknown partner reference"
  end

  test "rejects a transaction for a different wallet" do
    event = build_event({ "walletAddress" => "0x2222222222222222222222222222222222222222" })

    result = Webhooks::ProcessEvent.call(webhook_event: event)

    assert_equal :error, result[:status]
    assert_includes event.reload.processing_error, "Wallet address"
  end

  test "rejects a transaction without the wallet from the session snapshot" do
    event = build_event({ "walletAddress" => nil })

    result = Webhooks::ProcessEvent.call(webhook_event: event)

    assert_equal :error, result[:status]
    assert_includes event.reload.processing_error, "Wallet address"
  end

  test "refuses to process invalid signatures" do
    event = build_event({}, signature_valid: false)

    result = Webhooks::ProcessEvent.call(webhook_event: event)

    assert_equal :error, result[:status]
    assert_equal 0, OnrampTransaction.count
  end
end

# frozen_string_literal: true

require "test_helper"

class Coinbase::TransactionAttributesTest < ActiveSupport::TestCase
  WEBHOOK_PAYLOAD = {
    "eventType" => "onramp.transaction.updated",
    "transactionId" => "1f087a54-ff1f-62e8-9f85-aa77ac0499a5",
    "status" => "ONRAMP_TRANSACTION_STATUS_IN_PROGRESS",
    "type" => "ONRAMP_TRANSACTION_TYPE_BUY_AND_SEND",
    "userType" => "USER_TYPE_GUEST",
    "userId" => "4132b63ee21128686458155b28570289",
    "partnerUserRef" => "u1-testref1",
    "walletAddress" => "0xe0512E358C347cc2b1A42d057065CE642068b7Ba",
    "purchaseCurrency" => "USDC",
    "purchaseNetwork" => "ethereum",
    "purchaseAmount" => { "currency" => "USDC", "value" => "4.81" },
    "paymentSubtotal" => { "currency" => "USD", "value" => "4.81" },
    "paymentTotal" => { "currency" => "USD", "value" => "5" },
    "paymentTotalUsd" => { "currency" => "USD", "value" => "5" },
    "coinbaseFee" => { "currency" => "USD", "value" => "0" },
    "networkFee" => { "currency" => "USD", "value" => "0.19" },
    "exchangeRate" => { "currency" => "USDC", "value" => "1" },
    "paymentMethod" => "CARD",
    "country" => "US",
    "txHash" => "0x",
    "createdAt" => "2025-09-02T02:34:13Z",
    "completedAt" => "0001-01-01T00:00:00Z"
  }.freeze

  test "maps the webhook payload (camelCase)" do
    attrs = Coinbase::TransactionAttributes.from_webhook(WEBHOOK_PAYLOAD)

    assert_equal "1f087a54-ff1f-62e8-9f85-aa77ac0499a5", attrs[:transaction_id]
    assert_equal "u1-testref1", attrs[:partner_user_ref]
    assert_equal :in_progress, attrs[:status]
    assert_equal "ONRAMP_TRANSACTION_STATUS_IN_PROGRESS", attrs[:status_raw]
    assert_equal BigDecimal("4.81"), attrs[:purchase_amount]
    assert_equal BigDecimal("5"), attrs[:payment_total_usd]
    assert_equal "USD", attrs[:payment_currency]
    assert_equal BigDecimal("0.19"), attrs[:network_fee]
    assert_equal "CARD", attrs[:payment_method]
    assert_nil attrs[:tx_hash], "'0x' placeholder must normalize to nil"
    assert_nil attrs[:remote_completed_at], "year-1 timestamp must normalize to nil"
    assert_equal Time.iso8601("2025-09-02T02:34:13Z"), attrs[:remote_created_at]
  end

  test "maps the API payload (snake_case)" do
    api = {
      "transaction_id" => "1ee7a7ec-fdd1-6032-ad91-0e2bacb520d3",
      "status" => "ONRAMP_TRANSACTION_STATUS_SUCCESS",
      "purchase_currency" => "USDC",
      "purchase_network" => "base",
      "purchase_amount" => { "value" => "5", "currency" => "USDC" },
      "payment_total" => { "value" => "5.07", "currency" => "USD" },
      "payment_total_usd" => { "value" => "5.07", "currency" => "USD" },
      "payment_subtotal" => { "value" => "5", "currency" => "USD" },
      "coinbase_fee" => { "value" => "0", "currency" => "USD" },
      "network_fee" => { "value" => "0.07", "currency" => "USD" },
      "exchange_rate" => { "value" => "1", "currency" => "USDC" },
      "tx_hash" => "0x3181abc",
      "created_at" => "2023-09-26T20:06:07.076Z",
      "completed_at" => "2023-09-26T20:08:07.076Z",
      "country" => "US",
      "user_id" => "9f86d081",
      "payment_method" => "CARD",
      "wallet_address" => "0x3d7b",
      "partner_user_ref" => "u1-testref1",
      "type" => "ONRAMP_TRANSACTION_TYPE_BUY_AND_SEND"
    }

    attrs = Coinbase::TransactionAttributes.from_api(api)

    assert_equal "1ee7a7ec-fdd1-6032-ad91-0e2bacb520d3", attrs[:transaction_id]
    assert_equal :success, attrs[:status]
    assert_equal BigDecimal("5.07"), attrs[:payment_total]
    assert_equal BigDecimal("5.07"), attrs[:payment_total_usd]
    assert_equal "0x3181abc", attrs[:tx_hash]
    assert_equal Time.iso8601("2023-09-26T20:06:07.076Z"), attrs[:remote_created_at]
    assert_equal Time.iso8601("2023-09-26T20:08:07.076Z"), attrs[:remote_completed_at]
  end

  test "unknown status falls back to in_progress" do
    attrs = Coinbase::TransactionAttributes.from_webhook(WEBHOOK_PAYLOAD.merge("status" => "SOMETHING_NEW"))
    assert_equal :in_progress, attrs[:status]
  end
end

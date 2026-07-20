# frozen_string_literal: true

require "test_helper"

class Webhooks::CoinbaseControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @session = onramp_sessions(:one)
    @payload = {
      "eventType" => "onramp.transaction.success",
      "transactionId" => SecureRandom.uuid,
      "status" => "ONRAMP_TRANSACTION_STATUS_SUCCESS",
      "partnerUserRef" => @session.partner_user_ref,
      "walletAddress" => @session.user.account.wallet,
      "purchaseCurrency" => "USDC",
      "purchaseNetwork" => "base",
      "purchaseAmount" => { "currency" => "USDC", "value" => "50" },
      "paymentSubtotal" => { "currency" => "USD", "value" => "50" },
      "paymentTotal" => { "currency" => "USD", "value" => "52" },
      "paymentTotalUsd" => { "currency" => "USD", "value" => "52" },
      "coinbaseFee" => { "currency" => "USD", "value" => "2" },
      "networkFee" => { "currency" => "USD", "value" => "0" },
      "exchangeRate" => { "currency" => "USDC", "value" => "1" },
      "paymentMethod" => "CARD",
      "country" => "US",
      "userType" => "USER_TYPE_GUEST",
      "userId" => "u",
      "txHash" => "0xabc",
      "createdAt" => Time.current.iso8601,
      "completedAt" => Time.current.iso8601
    }
  end

  def post_webhook(body:, event_id: SecureRandom.uuid, signature: nil)
    post webhooks_coinbase_path,
         params: body,
         headers: {
           "CONTENT_TYPE" => "application/json",
           "X-Hook0-Id" => event_id,
           "X-Hook0-Signature" => signature || sign_webhook(body, event_id: event_id)
         }
  end

  test "stores, verifies and processes a signed delivery" do
    body = @payload.to_json

    assert_difference -> { WebhookEvent.count }, 1 do
      perform_enqueued_jobs do
        post_webhook(body: body)
      end
    end

    assert_response :ok
    event = WebhookEvent.last
    assert event.signature_valid?
    assert event.processed?, event.processing_error
    assert_equal "onramp.transaction.success", event.event_type
    assert_equal @payload["transactionId"], event.onramp_transaction&.transaction_id
  end

  test "acknowledges duplicates without reprocessing" do
    body = @payload.to_json
    event_id = SecureRandom.uuid

    perform_enqueued_jobs { post_webhook(body: body, event_id: event_id) }

    assert_no_difference -> { WebhookEvent.count } do
      assert_no_difference -> { OnrampTransaction.count } do
        post_webhook(body: body, event_id: event_id)
      end
    end
    assert_response :ok
  end

  test "rejects invalid signatures without storing them" do
    body = @payload.to_json

    assert_no_difference -> { WebhookEvent.count } do
      assert_no_difference -> { OnrampTransaction.count } do
        post_webhook(body: body, signature: "t=#{Time.now.to_i},h=content-type x-hook0-id,v1=#{'0' * 64}")
      end
    end

    assert_response :bad_request
  end

  test "rejects malformed JSON" do
    post webhooks_coinbase_path,
         params: "{not json",
         headers: { "CONTENT_TYPE" => "application/json", "X-Hook0-Signature" => "t=1,v0=x" }
    assert_response :bad_request
  end
end

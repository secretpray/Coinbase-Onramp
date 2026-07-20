# frozen_string_literal: true

require "test_helper"

class Webhooks::SimulateEventTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @target_url = "https://example.test/webhooks/coinbase"
  end

  test "delivers a signed webhook through Faraday" do
    stub = stub_request(:post, @target_url)
           .with do |request|
             signature = request.headers[Webhooks::VerifySignature::SIGNATURE_HEADER]
             timestamp = signature[/t=(\d+)/, 1]
             digest = signature[/v1=([a-f0-9]+)/, 1]
             names = signature[/h=([^,]+)/, 1]
             values = "application/json.#{request.headers['X-Hook0-Id']}"
             expected = OpenSSL::HMAC.hexdigest("SHA256", "test-webhook-secret", "#{timestamp}.#{names}.#{values}.#{request.body}")

             request.headers["Content-Type"] == "application/json" &&
               request.headers["X-Hook0-Id"].present? &&
               request.headers["X-Event-Type"] == "onramp.transaction.updated" &&
               ActiveSupport::SecurityUtils.secure_compare(digest, expected)
           end
           .to_return(status: 200, body: "")

    result = Webhooks::SimulateEvent.call(
      user: @user,
      event_type: "onramp.transaction.updated",
      status: "ONRAMP_TRANSACTION_STATUS_IN_PROGRESS",
      amount: "100",
      asset: "USDC",
      target_url: @target_url
    )

    assert_equal :ok, result[:status]
    assert_equal 200, result[:data][:http_status]
    assert result[:data][:event_id].present?
    assert_requested(stub)
  end
end

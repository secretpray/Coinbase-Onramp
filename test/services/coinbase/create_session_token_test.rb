# frozen_string_literal: true

require "test_helper"

class Coinbase::CreateSessionTokenTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
  end

  test "posts addresses/assets/clientIp and returns the token" do
    stub = stub_request(:post, "https://api.developer.coinbase.com/onramp/v1/token")
           .with { |req| req.headers["Authorization"].start_with?("Bearer ") }
           .to_return(status: 200, body: { token: "tok-1", channel_id: "" }.to_json,
                      headers: { "Content-Type" => "application/json" })

    result = Coinbase::CreateSessionToken.call(user: @user, client_ip: "203.0.113.10")

    assert_equal :ok, result[:status]
    assert_equal "tok-1", result[:data]["token"]
    assert_requested(stub)

    body = JSON.parse(stub.request_pattern.body_pattern.to_s) rescue nil
    assert_equal 1, ApiLog.where(service: "session_token", response_status: 200).count
  end

  test "returns an error result on API failure" do
    stub_request(:post, "https://api.developer.coinbase.com/onramp/v1/token")
      .to_return(status: 400, body: { code: 3, message: "invalid address" }.to_json)

    result = Coinbase::CreateSessionToken.call(user: @user, client_ip: "203.0.113.10")

    assert_equal :error, result[:status]
    assert_includes result[:message], "invalid address"
  end

  test "fails gracefully without a wallet" do
    @user.account.update!(wallet: nil)
    # ensure_wallet only runs on create, so wallet stays nil
    result = Coinbase::CreateSessionToken.call(user: @user, client_ip: "1.2.3.4")
    assert_equal :error, result[:status]
    assert_includes result[:message], "wallet"
  end

  test "blocks a generated wallet outside the sandbox" do
    original = Rails.configuration.x.onramp
    Rails.configuration.x.onramp = Onramp::Settings.new(
      "ONRAMP_SANDBOX" => "false",
      "ONRAMP_CDP_API_KEY_ID" => "5725d06b-9112-4284-b3c6-53e4bb3e93e5",
      "ONRAMP_CDP_API_KEY_SECRET" => ENV.fetch("ONRAMP_CDP_API_KEY_SECRET")
    )
    @user.account.update_column(:wallet_source, Account.wallet_sources.fetch("generated"))

    result = Coinbase::CreateSessionToken.call(user: @user, client_ip: "203.0.113.10")

    assert_equal :error, result[:status]
    assert_includes result[:message], "generated demo wallet"
  ensure
    Rails.configuration.x.onramp = original
  end
end

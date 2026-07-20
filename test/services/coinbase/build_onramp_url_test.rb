# frozen_string_literal: true

require "test_helper"

class Coinbase::BuildOnrampUrlTest < ActiveSupport::TestCase
  setup do
    @settings = Rails.configuration.x.onramp
  end

  test "builds the sandbox widget URL with all documented params" do
    result = Coinbase::BuildOnrampUrl.call(
      session_token: "token-123",
      partnerUserRef: "u1-abc",
      redirectUrl: "http://localhost:3000/onramp/return",
      defaultAsset: "USDC",
      defaultNetwork: "base",
      presetFiatAmount: "100",
      fiatCurrency: "USD",
      defaultPaymentMethod: "CARD"
    )

    assert_equal :ok, result[:status]
    url = URI(result[:data])
    assert_equal "pay-sandbox.coinbase.com", url.host
    assert_equal "/buy/select-asset", url.path
    query = CGI.parse(url.query)
    assert_equal [ "token-123" ], query["sessionToken"]
    assert_equal [ "u1-abc" ], query["partnerUserRef"]
    assert_equal [ "http://localhost:3000/onramp/return" ], query["redirectUrl"]
    assert_equal [ "USDC" ], query["defaultAsset"]
    assert_equal [ "base" ], query["defaultNetwork"]
    assert_equal [ "100" ], query["presetFiatAmount"]
    assert_equal [ "USD" ], query["fiatCurrency"]
    assert_equal [ "CARD" ], query["defaultPaymentMethod"]
  end

  test "drops unknown and blank params" do
    url = Coinbase::BuildOnrampUrl.call(session_token: "t", evil: "x", defaultAsset: "")[:data]
    assert_not_includes url, "evil"
    assert_not_includes url, "defaultAsset"
  end

  test "uses the production host when sandbox is off" do
    settings = Onramp::Settings.new({ "ONRAMP_SANDBOX" => "false" })
    Rails.configuration.x.onramp = settings

    url = Coinbase::BuildOnrampUrl.call(session_token: "t")[:data]
    assert_includes url, "https://pay.coinbase.com/"
  ensure
    Rails.configuration.x.onramp = @settings
  end
end

# frozen_string_literal: true

require "test_helper"

class Coinbase::JwtGeneratorTest < ActiveSupport::TestCase
  setup do
    @settings = Rails.configuration.x.onramp
    @token = Coinbase::JwtGenerator.call(method: :post, path: "/onramp/v1/token")
  end

  test "signs a verifiable EdDSA JWT" do
    verify_key = Ed25519::SigningKey.new(Base64.decode64(@settings.cdp_api_key_secret)[0, 32]).verify_key
    payload, header = JWT.decode(@token, verify_key, true, { algorithm: "EdDSA" })

    assert_equal "EdDSA", header["alg"]
    assert_equal "JWT", header["typ"]
    assert_equal @settings.cdp_api_key_id, header["kid"]
    assert header["nonce"].present?, "nonce header must be present and unique per token"
  end

  test "contains the documented claims" do
    verify_key = Ed25519::SigningKey.new(Base64.decode64(@settings.cdp_api_key_secret)[0, 32]).verify_key
    payload, = JWT.decode(@token, verify_key, true, { algorithm: "EdDSA" })

    assert_equal @settings.cdp_api_key_id, payload["sub"]
    assert_equal "cdp", payload["iss"]
    assert_equal [ "cdp_service" ], payload["aud"]
    assert_equal "POST api.developer.coinbase.com/onramp/v1/token", payload["uri"]
    assert_equal 120, payload["exp"] - payload["nbf"]
  end

  test "raises when the API key is not configured" do
    settings = Onramp::Settings.new({ "ONRAMP_CDP_API_KEY_ID" => "", "ONRAMP_CDP_API_KEY_SECRET" => "" })
    Rails.configuration.x.onramp = settings

    assert_raises(ApplicationService::NotConfiguredError) do
      Coinbase::JwtGenerator.call(method: :get, path: "/onramp/v1/buy/config")
    end
  ensure
    Rails.configuration.x.onramp = @settings
  end
end

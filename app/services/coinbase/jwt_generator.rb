# frozen_string_literal: true

require "base64"
require "securerandom"
require "jwt/eddsa"

module Coinbase
  # Generates a short-lived EdDSA JWT for the Coinbase CDP API, exactly as
  # documented in "JWT Authentication":
  #
  #   header: { alg: "EdDSA", typ: "JWT", kid: <key id>, nonce: <random> }
  #   claims: { sub: <key id>, iss: "cdp", aud: ["cdp_service"],
  #             nbf: now, exp: now + 120, uri: "METHOD host/path" }
  #
  # The CDP Secret API key secret is base64 of 64 bytes
  # (32-byte seed || 32-byte public key); signing uses the first 32 bytes.
  #
  # Tokens live 2 minutes and must be regenerated per request - no caching.
  class JwtGenerator < ApplicationService
    ISSUER = "cdp"
    AUDIENCE = "cdp_service"
    TTL = 120

    def initialize(method:, path:, host: Onramp::Settings::API_HOST)
      @method = method.to_s.upcase
      @path = path
      @host = host
      @settings = Rails.configuration.x.onramp
    end

    def call
      raise NotConfiguredError, "CDP API key is not configured" unless @settings.api_configured?

      JWT.encode(claims, signing_key, "EdDSA", headers)
    end

    private

    def signing_key
      decoded = Base64.decode64(@settings.cdp_api_key_secret)
      Ed25519::SigningKey.new(decoded[0, 32])
    end

    def headers
      {
        alg: "EdDSA",
        typ: "JWT",
        kid: @settings.cdp_api_key_id,
        nonce: SecureRandom.hex(16)
      }
    end

    def claims
      now = Time.now.to_i
      {
        sub: @settings.cdp_api_key_id,
        iss: ISSUER,
        aud: [ AUDIENCE ],
        nbf: now,
        exp: now + TTL,
        uri: "#{@method} #{@host}#{@path}"
      }
    end
  end
end

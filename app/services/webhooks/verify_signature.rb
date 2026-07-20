# frozen_string_literal: true

require "openssl"

module Webhooks
  # Verifies Coinbase webhook signatures ("Verify Signatures").
  #
  # Header: X-Hook0-Signature: t=<unix>,h=<header names>,v1=<hex>
  #
  #   v1 = hex HMAC-SHA256(secret, "#{t}.#{h}.#{values of headers listed in h, dot-joined}.#{raw_body}")
  #
  # Verification must run against the raw request body - never a re-serialized
  # JSON. Timestamps older than TOLERANCE seconds are rejected (replay).
  class VerifySignature < ApplicationService
    SIGNATURE_HEADER = "X-Hook0-Signature"
    TOLERANCE = 5.minutes

    def initialize(raw_body:, headers:, secret: Rails.configuration.x.onramp.webhook_secret, now: Time.current)
      @raw_body = raw_body.to_s
      @headers = headers
      @secret = secret
      @now = now
    end

    def call
      return verdict(false, "webhook secret is not configured") if @secret.blank?

      parts = parse_header
      return verdict(false, "missing or malformed #{SIGNATURE_HEADER} header") if parts.empty?

      timestamp = parts["t"].to_i
      return verdict(false, "stale timestamp") if (@now.to_i - timestamp).abs > TOLERANCE

      valid = verify_v1(parts)
      verdict(valid, valid ? nil : "signature mismatch")
    end

    private

    def verdict(valid, reason)
      ok({ valid: valid, reason: reason })
    end

    def parse_header
      raw = @headers[SIGNATURE_HEADER]
      return {} if raw.blank?

      raw.split(",").to_h { |pair| pair.split("=", 2) }
    end

    def verify_v1(parts)
      expected = parts["v1"]
      names = parts["h"]
      return false if expected.blank? || names.blank?

      values = names.split(" ").map { |name| @headers[name].to_s }.join(".")
      secure_equals?(hmac_hex("#{parts['t']}.#{names}.#{values}.#{@raw_body}"), expected)
    end

    def hmac_hex(payload)
      OpenSSL::HMAC.hexdigest("SHA256", @secret, payload)
    end

    def secure_equals?(a, b)
      a.bytesize == b.bytesize && Rack::Utils.secure_compare(a, b)
    end
  end
end

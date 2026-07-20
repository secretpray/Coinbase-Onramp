# frozen_string_literal: true

require "test_helper"

class Webhooks::VerifySignatureTest < ActiveSupport::TestCase
  SECRET = "test-webhook-secret"
  BODY = { "eventType" => "onramp.transaction.created", "transactionId" => "abc" }.to_json

  def headers_for(signature, extra = {})
    { "X-Hook0-Signature" => signature }.merge(extra)
  end

  test "accepts a valid v1 signature with signed headers" do
    timestamp = Time.now.to_i
    h = "content-type x-hook0-id"
    headers = { "content-type" => "application/json", "x-hook0-id" => "evt-1" }
    signed = "#{timestamp}.#{h}.application/json.evt-1.#{BODY}"
    v1 = OpenSSL::HMAC.hexdigest("SHA256", SECRET, signed)

    result = Webhooks::VerifySignature.call(
      raw_body: BODY, headers: headers_for("t=#{timestamp},h=#{h},v1=#{v1}", headers)
    )

    assert result[:data][:valid], result[:data][:reason]
  end

  test "rejects a signature over a tampered body" do
    timestamp = Time.now.to_i
    h = "content-type x-hook0-id"
    signature = OpenSSL::HMAC.hexdigest("SHA256", SECRET, "#{timestamp}.#{h}.application/json.evt-1.#{BODY}")

    result = Webhooks::VerifySignature.call(
      raw_body: BODY.sub("abc", "evil"), headers: headers_for("t=#{timestamp},h=#{h},v1=#{signature}", { "content-type" => "application/json", "x-hook0-id" => "evt-1" })
    )

    assert_not result[:data][:valid]
    assert_equal "signature mismatch", result[:data][:reason]
  end

  test "rejects a wrong secret" do
    timestamp = Time.now.to_i
    h = "content-type x-hook0-id"
    signature = OpenSSL::HMAC.hexdigest("SHA256", "wrong", "#{timestamp}.#{h}.application/json.evt-1.#{BODY}")

    result = Webhooks::VerifySignature.call(
      raw_body: BODY, headers: headers_for("t=#{timestamp},h=#{h},v1=#{signature}", { "content-type" => "application/json", "x-hook0-id" => "evt-1" })
    )

    assert_not result[:data][:valid]
  end

  test "rejects stale timestamps (replay protection)" do
    timestamp = 10.minutes.ago.to_i
    h = "content-type x-hook0-id"
    signature = OpenSSL::HMAC.hexdigest("SHA256", SECRET, "#{timestamp}.#{h}.application/json.evt-1.#{BODY}")

    result = Webhooks::VerifySignature.call(
      raw_body: BODY, headers: headers_for("t=#{timestamp},h=#{h},v1=#{signature}", { "content-type" => "application/json", "x-hook0-id" => "evt-1" })
    )

    assert_not result[:data][:valid]
    assert_equal "stale timestamp", result[:data][:reason]
  end

  test "rejects missing header and missing secret" do
    result = Webhooks::VerifySignature.call(raw_body: BODY, headers: {})
    assert_not result[:data][:valid]
    assert_includes result[:data][:reason], "malformed"

    result = Webhooks::VerifySignature.call(raw_body: BODY, headers: {}, secret: nil)
    assert_not result[:data][:valid]
    assert_includes result[:data][:reason], "not configured"
  end
end

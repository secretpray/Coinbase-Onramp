# frozen_string_literal: true

require "test_helper"

class ApiLogTest < ActiveSupport::TestCase
  test "redacts tokens recursively and inside URLs" do
    data = {
      "token" => "secret",
      "nested" => { "accessToken" => "oauth-secret" },
      "url" => "https://pay.coinbase.com/?sessionToken=secret&foo=ok"
    }

    sanitized = ApiLog.sanitize(data)

    assert_equal "[FILTERED]", sanitized["token"]
    assert_equal "[FILTERED]", sanitized.dig("nested", "accessToken")
    assert_includes sanitized["url"], "sessionToken=[FILTERED]"
    assert_includes sanitized["url"], "foo=ok"
  end
end

ENV["RAILS_ENV"] ||= "test"

# Test-only Coinbase Onramp configuration (throwaway keys, not real secrets).
# Set before the environment boots so config.x.onramp picks them up.
ENV["ONRAMP_SANDBOX"] = "true"
ENV["ONRAMP_WEBHOOK_SECRET"] = "test-webhook-secret"
ENV["ONRAMP_CDP_API_KEY_ID"] = "5725d06b-9112-4284-b3c6-53e4bb3e93e5"
ENV["ONRAMP_CDP_API_KEY_SECRET"] = "AAGU1UaEAfCHVcekxfu5ceyzcE/V9IvpshdLhtQGBIG1fhhbEH3MhAv/2pfMduXbtvEb64rxOAyefc6RRvDguw=="
ENV["ONRAMP_DEFAULT_BLOCKCHAINS"] = "base"
ENV["ONRAMP_DEFAULT_ASSETS"] = "USDC"
ENV["ONRAMP_DEFAULT_COUNTRY"] = "US"
ENV["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"] = "test-primary-key-000000000001"
ENV["ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY"] = "test-deterministic-key-00001"
ENV["ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT"] = "test-key-derivation-salt-0001"

require_relative "../config/environment"
require "rails/test_help"
require "webmock/minitest"
require "mocha/minitest"

WebMock.disable_net_connect!(allow_localhost: false)

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    setup { I18n.locale = I18n.default_locale }

    # Signs a webhook payload exactly like Coinbase's current v1 scheme.
    def sign_webhook(body, event_id:, secret: Rails.configuration.x.onramp.webhook_secret, timestamp: Time.now.to_i)
      names = "content-type x-hook0-id"
      values = "application/json.#{event_id}"
      signature = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{names}.#{values}.#{body}")
      "t=#{timestamp},h=#{names},v1=#{signature}"
    end
  end
end

class ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
end

# frozen_string_literal: true

require "test_helper"

class Coinbase::GetBuyConfigTest < ActiveSupport::TestCase
  setup { Rails.cache.clear }

  test "fetches and caches the Coinbase buy configuration" do
    stub = stub_request(:get, "https://api.developer.coinbase.com/onramp/v1/buy/config")
           .to_return(status: 200, body: { countries: [ { id: "US", payment_methods: [ { id: "CARD" } ] } ] }.to_json)

    first = Coinbase::GetBuyConfig.call
    second = Coinbase::GetBuyConfig.call

    assert_equal :ok, first[:status]
    assert_equal "US", first[:data].dig("countries", 0, "id")
    assert_equal first[:data], second[:data]
    assert_requested(stub, times: 1)
  end
end

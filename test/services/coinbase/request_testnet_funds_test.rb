# frozen_string_literal: true

require "test_helper"

class Coinbase::RequestTestnetFundsTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @user.account.update!(wallet: "0x742d35Cc6634C0532925a3b844Bc454e4438f44e")
    @settings = Rails.configuration.x.onramp
    @settings.stubs(:faucet_development?).returns(true)
  end

  test "requests Base Sepolia funds with a CDP-host-bound JWT and records the call" do
    stub = stub_request(:post, "https://api.cdp.coinbase.com/platform/v2/evm/faucet")
           .with do |request|
             payload = JSON.parse(request.body)
             token = request.headers.fetch("Authorization").delete_prefix("Bearer ")
             claims, = JWT.decode(token, nil, false)
             payload == {
               "network" => "base-sepolia", "address" => @user.account.wallet, "token" => "usdc"
             } && claims["uri"] == "POST api.cdp.coinbase.com/platform/v2/evm/faucet"
           end
           .to_return(status: 200, body: { transactionHash: "0xabc" }.to_json,
                      headers: { "Content-Type" => "application/json" })

    result = Coinbase::RequestTestnetFunds.call(user: @user, network: "base-sepolia", token: "USDC")

    assert_equal :ok, result[:status]
    assert_equal "0xabc", result[:data]["transactionHash"]
    assert_requested(stub)
    assert_equal 1, ApiLog.where(service: "faucet", response_status: 200).count
  end

  test "rejects an unsupported request before reaching Coinbase" do
    result = Coinbase::RequestTestnetFunds.call(user: @user, network: "base", token: "weth")

    assert_equal :error, result[:status]
    assert_includes result[:message], "supported testnet"
    assert_not_requested :post, %r{api\.cdp\.coinbase\.com/platform/v2/evm/faucet}
  end

  test "does not fund an automatically generated demo wallet" do
    @user.account.update_column(:wallet_source, Account.wallet_sources.fetch("generated"))

    result = Coinbase::RequestTestnetFunds.call(user: @user, network: "base-sepolia", token: "eth")

    assert_equal :error, result[:status]
    assert_includes result[:message], "generated demo wallet"
    assert_not_requested :post, %r{api\.cdp\.coinbase\.com/platform/v2/evm/faucet}
  end
end

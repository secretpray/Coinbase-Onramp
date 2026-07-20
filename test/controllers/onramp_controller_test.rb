# frozen_string_literal: true

require "test_helper"

class OnrampControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in @user
    Rails.cache.clear
  end

  test "creates a session token for the selected safe asset and network" do
    stub = stub_request(:post, "https://api.developer.coinbase.com/onramp/v1/token")
           .with do |request|
             body = JSON.parse(request.body)
             body["assets"] == [ "ETH" ] &&
               body.dig("addresses", 0, "blockchains") == [ "ethereum" ]
           end
           .to_return(status: 200, body: { token: "tok-1" }.to_json)

    assert_difference -> { OnrampSession.count }, 1 do
      post onramp_path, params: { asset: "ETH", network: "ethereum", amount: "20", fiat_currency: "USD", payment_method: "CARD" }
    end

    assert_response :success
    session = OnrampSession.last
    assert_equal [ "ETH" ], session.assets
    assert_equal [ "ethereum" ], session.blockchains
    assert_equal @user.account.wallet, session.wallet_address
    assert_requested(stub)
  end

  test "return status is scoped to the partner session reference" do
    session = onramp_sessions(:one)
    transaction = OnrampTransaction.create!(
      user: @user, account: @user.account, transaction_id: SecureRandom.uuid,
      partner_user_ref: session.partner_user_ref, status: :success,
      purchase_currency: "USDC", purchase_amount: 10
    )

    get onramp_return_status_path(partner_user_ref: session.partner_user_ref)

    assert_response :success
    assert_select "turbo-frame#return-status"
    assert_includes response.body, transaction.purchase_currency
  end

  test "rejects an amount below the form minimum on the server" do
    assert_no_difference -> { OnrampSession.count } do
      post onramp_path, params: { asset: "ETH", network: "ethereum", amount: "1" }
    end

    assert_redirected_to new_onramp_path
    assert_equal "Enter an amount of at least 5.", flash[:alert]
  end

  test "renders human-readable payment methods in custom listboxes" do
    stub_request(:get, "https://api.developer.coinbase.com/onramp/v1/buy/options?country=US")
      .to_return(status: 200, body: {}.to_json, headers: { "Content-Type" => "application/json" })

    get new_onramp_path

    assert_response :success
    assert_select "[data-controller='listbox']", minimum: 4
    assert_select "button[data-listbox-target='button'].items-center", minimum: 4
    assert_select "li[role='option']", text: "Credit or debit card"
    assert_select "select#payment_method.hidden", 1
  end

  test "uses the profile language for visible Onramp copy" do
    @user.user_profile.update!(locale: "de")
    stub_request(:get, "https://api.developer.coinbase.com/onramp/v1/buy/options?country=US")
      .to_return(status: 200, body: {}.to_json, headers: { "Content-Type" => "application/json" })

    get new_onramp_path

    assert_response :success
    assert_includes response.body, "Wallet aufladen"
    assert_includes response.body, "Kredit- oder Debitkarte"
  end

  test "uses Buy Config and Buy Options only when product defaults are unset" do
    settings = Rails.configuration.x.onramp
    settings.stubs(:default_assets).returns([])
    settings.stubs(:default_blockchains).returns([])

    config_stub = stub_request(:get, "https://api.developer.coinbase.com/onramp/v1/buy/config")
                  .to_return(status: 200, body: {
                    countries: [ { id: "US", payment_methods: [ { id: "CARD" } ] } ]
                  }.to_json)
    options_stub = stub_request(:get, "https://api.developer.coinbase.com/onramp/v1/buy/options?country=US")
                   .to_return(status: 200, body: {
                     payment_currencies: [ { id: "USD" } ],
                     purchase_currencies: [ { id: "USDC", networks: [ { name: "base" } ] } ]
                   }.to_json)

    get new_onramp_path

    assert_response :success
    assert_requested(config_stub)
    assert_requested(options_stub)
    assert_select "option[value='USDC']", 1
    assert_select "option[value='base']", 1
  end

  test "throttles quote requests per authenticated user and client IP" do
    10.times do
      post onramp_quote_path(format: :turbo_stream), params: { amount: "1" }
      assert_response :success
    end

    post onramp_quote_path(format: :turbo_stream), params: { amount: "1" }

    assert_response :too_many_requests
  end

  test "shows the development faucet as a confirmed, separate testnet action" do
    settings = Rails.configuration.x.onramp
    settings.stubs(:faucet_development?).returns(true)
    settings.stubs(:faucet_enabled?).returns(true)
    stub_request(:get, "https://api.developer.coinbase.com/onramp/v1/buy/options?country=US")
      .to_return(status: 200, body: {}.to_json, headers: { "Content-Type" => "application/json" })

    get new_onramp_path

    assert_response :success
    assert_select "h3", text: "Fund a testnet wallet"
    assert_select "button[data-confirm]", text: "Request test funds"
  end

  test "requests the faucet only through the development-only action" do
    settings = Rails.configuration.x.onramp
    settings.stubs(:faucet_development?).returns(true)
    @user.account.update!(wallet: "0x742d35Cc6634C0532925a3b844Bc454e4438f44e")
    stub_request(:post, "https://api.cdp.coinbase.com/platform/v2/evm/faucet")
      .to_return(status: 200, body: { transactionHash: "0xabc" }.to_json)

    post onramp_faucet_path, params: { faucet_network: "base-sepolia", faucet_token: "eth" }

    assert_redirected_to new_onramp_path
    assert_equal "ETH test funds requested. The transaction is being sent on-chain.", flash[:notice]
    assert_equal "0xabc", flash[:faucet_transaction_hash]
  end
end

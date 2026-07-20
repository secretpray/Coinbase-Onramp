# frozen_string_literal: true

require "test_helper"

class Coinbase::SyncUserTransactionsTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @session = onramp_sessions(:one)
    @url = "https://api.developer.coinbase.com/onramp/v1/buy/user/#{@session.partner_user_ref}/transactions"
  end

  test "follows every page of a user's transaction history" do
    first = stub_request(:get, @url)
            .with(query: { "page_size" => "100" })
            .to_return(json_response(transactions: [ transaction("first") ], next_page_key: "page-2"))
    second = stub_request(:get, @url)
             .with(query: { "page_size" => "100", "page_key" => "page-2" })
             .to_return(json_response(transactions: [ transaction("second") ]))

    result = Coinbase::SyncUserTransactions.call(user: @user)

    assert_equal :ok, result[:status]
    assert_equal 2, result[:data][:synced]
    assert_equal 2, OnrampTransaction.count
    assert_requested(first)
    assert_requested(second)
  end

  private

  def transaction(suffix)
    {
      transaction_id: "7b664f0a-3b40-43d5-9c0c-#{suffix.rjust(12, '0')}",
      partner_user_ref: @session.partner_user_ref,
      status: "ONRAMP_TRANSACTION_STATUS_SUCCESS",
      purchase_currency: "USDC",
      purchase_network: "base",
      purchase_amount: { value: "10", currency: "USDC" },
      payment_total: { value: "10", currency: "USD" },
      payment_total_usd: { value: "10", currency: "USD" },
      wallet_address: @session.wallet_address,
      created_at: 2.minutes.ago.iso8601,
      completed_at: Time.current.iso8601
    }
  end

  def json_response(data)
    { status: 200, body: data.to_json, headers: { "Content-Type" => "application/json" } }
  end
end

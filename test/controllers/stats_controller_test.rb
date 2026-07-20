# frozen_string_literal: true

require "test_helper"

class StatsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in @user
  end

  test "renders dependency-free trend and breakdown charts for purchases" do
    OnrampTransaction.create!(
      user: @user,
      account: @user.account,
      transaction_id: SecureRandom.uuid,
      status: :success,
      payment_method: "CARD",
      payment_total_usd: 25,
      purchase_currency: "USDC",
      purchase_amount: 24.5
    )

    get stats_path

    assert_response :success
    assert_select "[data-testid='trend-chart']", 1
    assert_select "[data-testid='breakdown-chart']", minimum: 3
    assert_includes response.body, "Credit or debit card"
    assert_not_includes response.body, "Error Loading Chart"
  end
end

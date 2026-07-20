# frozen_string_literal: true

require "test_helper"

class OnrampTransactionTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @account = @user.account
  end

  def build_tx(status:, credited: false, total: "100")
    OnrampTransaction.create!(
      user: @user, account: @account,
      transaction_id: SecureRandom.uuid,
      partner_user_ref: "u1-testref1",
      status: status,
      payment_total_usd: BigDecimal(total),
      balance_credited: credited
    )
  end

  test "credit_balance! credits exactly once" do
    tx = build_tx(status: :success)
    before = @account.balance

    assert tx.credit_balance!
    assert_equal before + 100, @account.reload.balance
    assert_not tx.credit_balance!, "second call must be a no-op"
    assert_equal before + 100, @account.reload.balance
  end

  test "credit_balance! ignores non-success transactions" do
    assert_not build_tx(status: :in_progress).credit_balance!
    assert_not build_tx(status: :failed).credit_balance!
  end

  test "credit_balance! does not treat a non-USD total as USD" do
    tx = OnrampTransaction.create!(
      user: @user, account: @account, transaction_id: SecureRandom.uuid,
      partner_user_ref: "u1-testref1", status: :success,
      payment_total: BigDecimal("100"), payment_currency: "EUR"
    )

    assert_not tx.credit_balance!
    assert_equal 0, @account.reload.balance
    assert_not tx.reload.balance_credited?
  end

  test "upsert_from_payload is idempotent on transaction_id" do
    attrs = { transaction_id: "tx-1", user: @user, account: @account, status: :in_progress }
    first = OnrampTransaction.upsert_from_payload(attrs)
    second = OnrampTransaction.upsert_from_payload(attrs.merge(status: :success))

    assert_equal first.id, second.id
    assert second.success?
  end

  test "does not regress a terminal status from a late event" do
    completed_at = Time.current
    tx = OnrampTransaction.upsert_from_payload(
      transaction_id: "terminal-tx", user: @user, account: @account,
      status: :success, remote_completed_at: completed_at
    )

    late = OnrampTransaction.upsert_from_payload(
      transaction_id: "terminal-tx", user: @user, account: @account,
      status: :in_progress, remote_created_at: 1.minute.ago
    )

    assert_equal tx.id, late.id
    assert late.success?
  end
end

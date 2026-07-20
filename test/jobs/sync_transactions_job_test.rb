# frozen_string_literal: true

require "test_helper"

class SyncTransactionsJobTest < ActiveJob::TestCase
  test "stores a durable watermark after a successful global reconciliation" do
    Coinbase::SyncAllTransactions.expects(:call)
      .with(start_date: 7.days.ago.to_date, end_date: Date.tomorrow)
      .returns(status: :ok)

    SyncTransactionsJob.perform_now

    state = OnrampSyncState.find_by!(scope: SyncTransactionsJob::SCOPE)
    assert_in_delta Time.current.to_f, state.last_completed_at.to_f, 2.seconds
  end

  test "uses a one day overlap from the previous successful watermark" do
    state = OnrampSyncState.create!(scope: SyncTransactionsJob::SCOPE, last_completed_at: 2.days.ago)

    Coinbase::SyncAllTransactions.expects(:call)
      .with(start_date: 3.days.ago.to_date, end_date: Date.tomorrow)
      .returns(status: :ok)

    SyncTransactionsJob.perform_now

    assert state.reload.last_completed_at > 1.minute.ago
  end
end

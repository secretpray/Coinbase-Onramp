# frozen_string_literal: true

# Periodic reconciliation with the Transactions API. Coinbase sends no
# terminal webhook event when a user abandons the widget, and deliveries can
# be missed - this job keeps local state honest.
class SyncTransactionsJob < ApplicationJob
  queue_as :default
  SCOPE = "global_transactions"
  INITIAL_LOOKBACK = 7.days
  OVERLAP = 1.day

  def perform
    return unless Rails.configuration.x.onramp.api_configured?

    state = OnrampSyncState.find_or_create_by!(scope: SCOPE)
    state.with_lock do
      result = Coinbase::SyncAllTransactions.call(
        start_date: start_date(state),
        end_date: Date.tomorrow
      )
      state.update!(last_completed_at: Time.current) if result[:status] == :ok
    end
  end

  private

  # Coinbase history is date-based, so re-read one day at every boundary. The
  # transaction upsert makes this overlap idempotent while avoiding a full
  # scan from the first ever session on every 15-minute run.
  def start_date(state)
    return INITIAL_LOOKBACK.ago.to_date if state.last_completed_at.blank?

    (state.last_completed_at - OVERLAP).to_date
  end
end

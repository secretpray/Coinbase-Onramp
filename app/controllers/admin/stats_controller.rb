# frozen_string_literal: true

module Admin
  # Global analytics across all users.
  class StatsController < BaseController
    def show
      scope = OnrampTransaction.all
      started = OnrampSession.count
      purchases = scope.success.count
      @totals = {
        funded_usd: scope.success.sum(:payment_total_usd),
        purchases: purchases,
        started: started,
        conversion_percent: started.positive? ? (purchases.fdiv(started) * 100).round(1) : 0,
        in_progress: scope.in_progress.count,
        failed: scope.failed.count,
        fees_usd: scope.success.sum(:coinbase_fee) + scope.success.sum(:network_fee),
        users_with_purchases: scope.success.distinct.count(:user_id)
      }
      @volume_by_day = scope.success.group_by_day(:created_at, last: 30).sum(:payment_total_usd)
      @count_by_status = scope.group(:status).count
      @by_payment_method = scope.success.group(:payment_method).sum(:payment_total_usd)
      @by_purchase_currency = scope.success.group(:purchase_currency).sum(:purchase_amount)
      @top_users = User.joins(:onramp_transactions)
                       .where(onramp_transactions: { status: :success })
                       .group("users.email")
                       .order(Arel.sql("SUM(onramp_transactions.payment_total_usd) DESC"))
                       .limit(10)
                       .sum("onramp_transactions.payment_total_usd")
    end

    # POST /admin/transactions/sync - reconciliation via the history API.
    def sync
      result = Coinbase::SyncAllTransactions.call(user: current_user)

      if result[:status] == :ok
        redirect_to admin_stats_path, notice: t("transactions.synced", count: result[:data][:synced])
      else
        redirect_to admin_stats_path, alert: result[:message]
      end
    end
  end
end

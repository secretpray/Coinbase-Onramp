# frozen_string_literal: true

# Personal analytics for the current user (global analytics lives in Admin::StatsController).
class StatsController < ApplicationController
  def show
    scope = current_user.onramp_transactions
    @totals = {
      funded_usd: scope.success.sum(:payment_total_usd),
      purchases: scope.success.count,
      in_progress: scope.in_progress.count,
      failed: scope.failed.count,
      fees_usd: scope.success.sum(:coinbase_fee) + scope.success.sum(:network_fee)
    }
    @volume_by_day = scope.success.group_by_day(:created_at, last: 30).sum(:payment_total_usd)
    @count_by_day = scope.group_by_day(:created_at, last: 30).count
    @by_payment_method = scope.success.group(:payment_method).sum(:payment_total_usd)
    @by_purchase_currency = scope.success.group(:purchase_currency).sum(:purchase_amount)
  end
end

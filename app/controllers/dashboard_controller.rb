# frozen_string_literal: true

class DashboardController < ApplicationController
  def index
    @settings = Rails.configuration.x.onramp
    @account = current_user.account
    @recent_transactions = current_user.onramp_transactions.recent.limit(5)
    @stats = {
      total_funded: current_user.onramp_transactions.success.sum(:payment_total_usd),
      succeeded: current_user.onramp_transactions.success.count,
      in_progress: current_user.onramp_transactions.in_progress.count,
      failed: current_user.onramp_transactions.failed.count
    }
  end
end

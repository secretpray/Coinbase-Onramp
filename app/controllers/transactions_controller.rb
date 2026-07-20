# frozen_string_literal: true

class TransactionsController < ApplicationController
  def index
    scope = current_user.onramp_transactions.recent
    scope = scope.where(status: params[:status]) if params[:status].presence_in(%w[in_progress success failed])
    @pagy, @transactions = pagy(:offset, scope, limit: per_page)
  end

  def show
    @transaction = current_user.onramp_transactions.find(params[:id])
    @events = @transaction.webhook_events.recent
  end

  # POST /transactions/sync - manual fallback for missed webhooks.
  def sync
    result = Coinbase::SyncUserTransactions.call(user: current_user)

    if result[:status] == :ok
      redirect_to transactions_path, notice: t("transactions.synced", count: result[:data][:synced])
    else
      redirect_to transactions_path, alert: result[:message]
    end
  end

  private

  def per_page
    current_user.user_profile&.table_items_per_page.presence || 25
  end
end

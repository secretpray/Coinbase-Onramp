# frozen_string_literal: true

module Admin
  # Simulates Coinbase webhook deliveries against our own endpoint: builds a
  # sample payload straight from the docs, signs it with the configured
  # webhook secret and POSTs it to /webhooks/coinbase. Lets the whole
  # pipeline (signature check -> storage -> processing -> balance credit) be
  # exercised without a tunnel or a CDP subscription.
  class WebhookSimulatorsController < BaseController
    def new
      @users = User.order(:email).includes(:account)
      @event_types = WebhookEvent::ONRAMP_EVENT_TYPES
    end

    def create
      user = User.find(params[:user_id])
      result = Webhooks::SimulateEvent.call(
        user: user,
        event_type: params[:event_type],
        status: params[:tx_status],
        amount: params[:amount],
        asset: params[:asset],
        target_url: webhooks_coinbase_url
      )

      if result[:status] == :ok
        redirect_to admin_webhook_events_path, notice: t("admin.simulator.sent", status: result[:data][:http_status])
      else
        redirect_to new_admin_webhook_simulator_path, alert: result[:message]
      end
    end
  end
end

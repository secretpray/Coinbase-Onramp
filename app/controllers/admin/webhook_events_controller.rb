# frozen_string_literal: true

module Admin
  class WebhookEventsController < BaseController
    def index
      scope = WebhookEvent.recent
      scope = scope.where(event_type: params[:event_type]) if params[:event_type].present?
      scope = scope.where(processed: params[:processed]) if params[:processed].presence_in(%w[true false])
      @pagy, @events = pagy(:offset, scope, limit: 25)
    end

    def show
      @event = WebhookEvent.find(params[:id])
    end

    # POST /admin/webhook_events/:id/reprocess - replay processing
    # (idempotent: transaction upsert and once-only balance credit).
    def reprocess
      event = WebhookEvent.find(params[:id])
      result = Webhooks::ProcessEvent.call(webhook_event: event, force: true)

      if result[:status] == :ok
        redirect_to admin_webhook_event_path(event), notice: t("flash.saved")
      else
        redirect_to admin_webhook_event_path(event), alert: result[:message]
      end
    end
  end
end

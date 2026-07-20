# frozen_string_literal: true

class ProcessWebhookEventJob < ApplicationJob
  queue_as :default

  def perform(webhook_event_id)
    event = WebhookEvent.find_by(id: webhook_event_id)
    return unless event

    Webhooks::ProcessEvent.call(webhook_event: event)
  end
end

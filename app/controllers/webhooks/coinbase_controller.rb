# frozen_string_literal: true

module Webhooks
  # Receives Coinbase webhook deliveries. Best practices from the docs:
  # acknowledge quickly (200) and process asynchronously in a background job.
  #
  # Every valid delivery is stored (idempotent on the X-Hook0-Id header), signature
  # verification runs against the raw body, and only valid onramp events are
  # queued for processing.
  class CoinbaseController < ActionController::Base
    skip_forgery_protection
    before_action :verify_user_agent # no-op hook for future allowlisting
    rate_limit to: 120, within: 1.minute, by: -> { request.remote_ip }, only: :create

    def create
      raw_body = request.raw_post
      payload = parse_json(raw_body)
      return head :bad_request if payload.nil?
      return head :bad_request unless signature_valid?(raw_body)

      id = event_id
      return head :bad_request if id.blank?

      event = WebhookEvent.find_or_initialize_by(event_id: id)
      return head :ok if event.persisted? # duplicate delivery

      event.assign_attributes(
        event_type: payload["eventType"],
        payload: payload,
        received_at: Time.current,
        signature_valid: true
      )
      event.save!

      ProcessWebhookEventJob.perform_later(event.id) if event.onramp?
      head :ok
    end

    private

    def verify_user_agent; end

    def event_id
      request.headers["X-Hook0-Id"].presence
    end

    def parse_json(raw_body)
      JSON.parse(raw_body)
    rescue JSON::ParserError
      nil
    end

    def signature_valid?(raw_body)
      Webhooks::VerifySignature
        .call(raw_body: raw_body, headers: request.headers)
        .dig(:data, :valid)
    end
  end
end

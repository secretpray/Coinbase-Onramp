# frozen_string_literal: true

module Webhooks
  # Processes a stored WebhookEvent: normalizes the payload, upserts the
  # OnrampTransaction and credits the account balance on success (exactly
  # once). Failures are recorded on the event for admin inspection/replay.
  class ProcessEvent < ApplicationService
    def initialize(webhook_event:, force: false)
      @event = webhook_event
      @force = force
    end

    def call
      return ok(@event.onramp_transaction) if @event.processed? && !@force
      return fail_with("signature invalid") unless @event.signature_valid?
      return fail_with("not an onramp event") unless @event.onramp?

      attrs = Coinbase::TransactionAttributes.from_webhook(@event.payload)
      attribution = Coinbase::AttributeTransaction.call(partner_user_ref: attrs[:partner_user_ref])
      return fail_with(attribution[:message]) unless attribution[:status] == :ok
      validation = Coinbase::ValidateSessionPurchase.call(transaction_attrs: attrs, session: attribution[:data])
      return fail_with(validation[:message]) unless validation[:status] == :ok

      tx = OnrampTransaction.upsert_from_payload(attrs.merge(attribution[:data].slice(:user, :account, :sandbox)))
      tx.credit_balance! if tx.success?

      @event.update!(processed: true, processed_at: Time.current,
                     processing_error: nil, onramp_transaction: tx)
      ok(tx)
    rescue StandardError => e
      fail_with("#{e.class}: #{e.message}")
    end

    private

    def fail_with(message)
      @event.update!(processed: false, processing_error: message)
      error(message)
    end
  end
end

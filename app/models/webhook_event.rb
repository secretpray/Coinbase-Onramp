# frozen_string_literal: true

# A raw Coinbase webhook delivery. The +event_id+ (X-Hook0-Id header) is
# unique, which makes processing idempotent: duplicates are acknowledged but
# not re-processed.
class WebhookEvent < ApplicationRecord
  belongs_to :onramp_transaction, optional: true

  validates :event_id, presence: true, uniqueness: true
  validates :received_at, presence: true

  scope :recent, -> { order(received_at: :desc) }
  scope :unprocessed, -> { where(processed: false) }

  ONRAMP_EVENT_TYPES = %w[
    onramp.transaction.created
    onramp.transaction.updated
    onramp.transaction.success
    onramp.transaction.failed
  ].freeze

  def onramp?
    ONRAMP_EVENT_TYPES.include?(event_type) || payload["eventType"].to_s.start_with?("onramp.")
  end
end

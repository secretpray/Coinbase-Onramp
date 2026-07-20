# frozen_string_literal: true

# Audit log of outgoing Coinbase CDP API requests (see Coinbase::Client).
class ApiLog < ApplicationRecord
  belongs_to :user, optional: true

  SERVICES = %w[
    session_token buy_options buy_quote
    user_transactions transactions faucet
  ].freeze

  validates :service, presence: true, inclusion: { in: SERVICES }
  validates :method, :url, presence: true

  scope :recent, -> { order(created_at: :desc) }

  SECRET_KEYS = %w[token sessiontoken accesstoken refreshtoken authorization].freeze

  def self.sanitize(value, key: nil)
    return "[FILTERED]" if key.to_s.downcase.delete("_").in?(SECRET_KEYS)

    case value
    when Hash
      value.to_h.each_with_object({}) do |(nested_key, item), result|
        result[nested_key] = sanitize(item, key: nested_key)
      end
    when Array
      value.map { |item| sanitize(item) }
    when String
      value.gsub(/([?&](?:sessionToken|token)=)[^&\s]+/i, '\\1[FILTERED]')
    else
      value
    end
  end

  def sanitized_request_body
    self.class.sanitize(request_body || {})
  end

  def sanitized_response_body
    self.class.sanitize(response_body || {})
  end

  def success?
    response_status.to_i.between?(200, 299)
  end
end

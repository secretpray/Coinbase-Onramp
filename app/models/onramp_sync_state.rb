# frozen_string_literal: true

# Durable watermark for bounded polling of Coinbase's global transaction
# history. A database record (rather than process memory/cache) keeps the
# cursor consistent across deploys and multiple job workers.
class OnrampSyncState < ApplicationRecord
  validates :scope, presence: true, uniqueness: true
end

# frozen_string_literal: true

# Base class for service objects, following Cube's convention:
#   SomeService.call(arg) # => { status: :ok, data: ... } or { status: :error, message: ... }
class ApplicationService
  class NotConfiguredError < StandardError; end

  def self.call(...)
    new(...).call
  end

  private

  def ok(data = nil)
    { status: :ok, data: data }
  end

  def error(message, data = nil)
    { status: :error, message: message, data: data }
  end
end

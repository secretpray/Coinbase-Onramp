# frozen_string_literal: true

module Coinbase
  # Authenticated HTTP client for the Coinbase CDP Onramp API
  # (api.developer.coinbase.com). Every request is signed with a fresh
  # EdDSA JWT (see JwtGenerator) and recorded in ApiLog.
  #
  #   client = Coinbase::Client.new(user: current_user)
  #   client.post("/onramp/v1/token", service: "session_token", body: { ... })
  #   # => { status: :ok, data: {...} } | { status: :error, message: "...", data: {...} }
  class Client
    OPEN_TIMEOUT = 5
    TIMEOUT = 15

    def initialize(user: nil, settings: Rails.configuration.x.onramp,
                   api_host: Onramp::Settings::API_HOST, base_url: Onramp::Settings::API_BASE_URL,
                   retry_max: 2)
      @user = user
      @settings = settings
      @api_host = api_host
      @base_url = base_url
      @retry_max = retry_max
    end

    def get(path, service:, params: {})
      request(:get, path, service: service, params: params)
    end

    def post(path, service:, body: {})
      request(:post, path, service: service, body: body)
    end

    private

    def request(method, path, service:, params: nil, body: nil)
      return { status: :error, message: "CDP API key is not configured" } unless @settings.api_configured?

      token = JwtGenerator.call(method: method, path: path, host: @api_host)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      response = connection(token).public_send(method) do |req|
        req.url(path)
        req.params = params if params.present?
        req.body = body.to_json if body
      end
      duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
      parsed = parse_body(response.body)
      log_request(service, method, path, body || params, response.status, parsed, duration_ms)

      if response.status.between?(200, 299)
        { status: :ok, data: parsed }
      else
        { status: :error, message: error_message(parsed, response.status), data: parsed }
      end
    rescue Faraday::Error => e
      log_request(service, method, path, body || params, nil, { error: e.message }, nil)
      { status: :error, message: "Connection to Coinbase failed: #{e.message}" }
    end

    def connection(token)
      Faraday.new(url: @base_url) do |f|
        f.request :retry, max: @retry_max, interval: 0.2, backoff_factor: 2,
                          retry_statuses: [ 429, 500, 502, 503, 504 ] if @retry_max.positive?
        f.headers["Authorization"] = "Bearer #{token}"
        f.headers["Content-Type"] = "application/json"
        f.options.open_timeout = OPEN_TIMEOUT
        f.options.timeout = TIMEOUT
        f.adapter Faraday.default_adapter
      end
    end

    def parse_body(raw)
      return {} if raw.blank?

      JSON.parse(raw)
    rescue JSON::ParserError
      { "raw" => raw }
    end

    # Coinbase v1 errors use a gRPC-style shape: { code, message, details }.
    def error_message(parsed, http_status)
      message = parsed.is_a?(Hash) && (parsed["message"] || parsed.dig("error", "message"))
      "Coinbase API error (#{http_status}): #{message.presence || parsed.to_s.truncate(300)}"
    end

    def log_request(service, method, path, request_payload, status, response_body, duration_ms)
      ApiLog.create!(
        user: @user,
        service: service,
        method: method.to_s.upcase,
        url: "#{@base_url}#{path}",
        request_body: ApiLog.sanitize(request_payload),
        response_status: status,
        response_body: ApiLog.sanitize(response_body),
        duration_ms: duration_ms
      )
    rescue ActiveRecord::ActiveRecordError => e
      Rails.logger.warn("[Coinbase::Client] failed to write ApiLog: #{e.message}")
    end
  end
end

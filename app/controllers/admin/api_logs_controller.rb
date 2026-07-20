# frozen_string_literal: true

module Admin
  class ApiLogsController < BaseController
    def index
      scope = ApiLog.recent.includes(:user)
      scope = scope.where(service: params[:service]) if params[:service].presence_in(ApiLog::SERVICES)
      @pagy, @api_logs = pagy(:offset, scope, limit: 25)
    end

    def show
      @api_log = ApiLog.find(params[:id])
    end
  end
end

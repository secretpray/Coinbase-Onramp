# frozen_string_literal: true

class ApplicationController < ActionController::Base
  include Pagy::Method

  before_action :authenticate_user!
  before_action :set_locale

  helper_method :current_theme, :theme_preference, :current_locale

  private

  def set_locale
    I18n.locale = current_locale
  end

  def current_locale
    current_user&.user_profile&.locale.presence_in(UserProfile::LOCALES) ||
      cookies[:locale].presence_in(UserProfile::LOCALES) ||
      I18n.default_locale.to_s
  end

  # The actual system choice is resolved in the head before styles load. The
  # server only needs a deterministic fallback for the initial HTML class.
  def theme_preference
    @theme_preference ||=
      current_user&.user_profile&.theme.presence_in(%w[system light dark]) ||
      cookies[:theme].presence_in(%w[system light dark]) ||
      "system"
  end

  def current_theme
    theme_preference == "dark" ? "dark" : "light"
  end

  def require_admin!
    redirect_to root_path, alert: t("flash.not_authorized") unless current_user&.admin?
  end
end

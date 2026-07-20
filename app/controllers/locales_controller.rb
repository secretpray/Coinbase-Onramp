# frozen_string_literal: true

# Mirrors Cube's locale switcher. Guests keep the choice in a cookie, while a
# signed-in user's profile remains the durable source of truth.
class LocalesController < ApplicationController
  skip_before_action :authenticate_user!, only: :switch

  def switch
    locale = params[:locale].to_s.presence_in(UserProfile::LOCALES) || I18n.default_locale.to_s
    I18n.locale = locale

    if current_user
      current_user.user_profile.update!(locale: locale)
    else
      cookies[:locale] = { value: locale, expires: 1.year.from_now, same_site: :lax }
    end

    redirect_to safe_return_path
  end

  private

  def safe_return_path
    return root_path if request.referer.blank?

    uri = URI.parse(request.referer)
    uri.host == request.host ? request.referer : root_path
  rescue URI::InvalidURIError
    root_path
  end
end

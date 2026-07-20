# frozen_string_literal: true

require "test_helper"

class LocalesControllerTest < ActionDispatch::IntegrationTest
  test "persists a supported language for the signed-in user" do
    user = users(:one)
    sign_in user

    get switch_locale_path(locale: "uk")

    assert_redirected_to root_path
    assert_equal "uk", user.user_profile.reload.locale
  end

  test "rejects unsupported and Russian locale values" do
    get switch_locale_path(locale: "ru")

    assert_redirected_to root_path
    assert_equal "en", cookies[:locale]
  end

  test "shows the current locale with its country flag" do
    user = users(:one)
    user.user_profile.update!(locale: "uk")
    sign_in user

    get root_path

    assert_response :success
    assert_select "img[src*='locales/uk']", minimum: 2
  end
end

module ApplicationHelper
  LOCALE_NAMES = {
    "en" => "English",
    "de" => "Deutsch",
    "it" => "Italiano",
    "uk" => "Українська"
  }.freeze

  def locale_options
    UserProfile::LOCALES.map { |locale| [ LOCALE_NAMES.fetch(locale), locale ] }
  end

  def current_locale_name
    LOCALE_NAMES.fetch(current_locale.to_s, LOCALE_NAMES.fetch("en"))
  end

  def locale_flag(locale, classes: "size-4")
    image_tag("locales/#{locale}.svg", class: "#{classes} shrink-0 rounded-[2px]", alt: "", aria: { hidden: true })
  end
end

# frozen_string_literal: true

Decidim.configure do |config|
  config.available_locales = %w[es en]
  config.default_locale = "es"
end

# decidim_core.setup_i18n runs before config/initializers, so sync Rails I18n too.
Rails.application.config.i18n.available_locales = Decidim.available_locales
Rails.application.config.i18n.default_locale = Decidim.default_locale

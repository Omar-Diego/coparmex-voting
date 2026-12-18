# frozen_string_literal: true

namespace :coparmex do
  desc "Apply COPARMEX branding (logo, colors, Querétaro hero) and state-focused homepage blocks"
  task apply_branding: :environment do
    organization = Decidim::Organization.first
    abort "No Decidim::Organization found. Create one in /system first." unless organization

    Coparmex::BrandingConfigurator.call(organization)
    puts "COPARMEX branding applied to '#{organization.name["es"] || organization.host}'."
  end
end

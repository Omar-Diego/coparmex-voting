# frozen_string_literal: true

namespace :coparmex do
  desc "Apply COPARMEX branding (logo, colors, Querétaro hero) and state-focused homepage blocks"
  task apply_branding: :environment do
    organization = Decidim::Organization.first
    abort "No Decidim::Organization found. Create one in /system first." unless organization

    Coparmex::BrandingConfigurator.call(organization)
    puts "COPARMEX branding applied to '#{organization.name["es"] || organization.host}'."
  end

  desc "Clean pregenerated Faker data and populate all 32 Mexican states with official COPARMEX info and stock photos"
  task seed_states: :environment do
    organization = Decidim::Organization.first
    abort "No Decidim::Organization found. Create one in /system first." unless organization

    Coparmex::BrandingConfigurator.call(organization)
    assemblies = Coparmex::StatesSeeder.call(organization, clean_fake: true)
    puts "Seeded #{assemblies.size} Mexican states for '#{organization.name["es"] || organization.host}'."
  end
end

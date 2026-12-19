# frozen_string_literal: true

require "test_helper"

class CoparmexBrandingTest < ActiveSupport::TestCase
  setup do
    @organization = Decidim::Organization.create!(
      name: { "es" => "Org Prueba #{SecureRandom.hex(3)}", "en" => "Test Org #{SecureRandom.hex(3)}" },
      host: "branding-#{SecureRandom.hex(4)}.lvh.me",
      default_locale: "es",
      available_locales: %w(es en),
      reference_prefix: "CB",
      tos_version: Time.current,
      twitter_handler: "street",
      facebook_handler: "pug",
      colors: {
        "primary" => "#086263",
        "secondary" => "#811380",
        "tertiary" => "#abac53"
      }
    )

    @qro_assembly = Decidim::Assembly.create!(
      organization: @organization,
      title: { "es" => "Queretaro", "en" => "Queretaro" },
      subtitle: { "es" => "TRY 2", "en" => "TRY 2" },
      short_description: { "es" => "Prueba", "en" => "Test" },
      description: { "es" => "Completa", "en" => "Full" },
      slug: "qro",
      promoted: false,
      published_at: Time.current
    )

    # Simulate legacy published blocks that must be deactivated by branding setup.
    %w(sub_hero stats highlighted_content_banner footer_sub_hero).each_with_index do |manifest_name, idx|
      Decidim::ContentBlock.create!(
        organization: @organization,
        scope_name: :homepage,
        manifest_name:,
        weight: idx + 1,
        published_at: Time.current
      )
    end
  end

  test "homepage registers COPARMEX blocks and unregisters unused Decidim blocks" do
    registered = Decidim.content_blocks.for(:homepage).map(&:name)

    assert_includes registered, :hero
    assert_includes registered, :highlighted_assemblies
    assert_includes registered, :coparmex_voting_process
    assert_includes registered, :coparmex_institutional_trust
    assert_includes registered, :coparmex_help_faq
    assert_not_includes registered, :highlighted_processes
    assert_not_includes registered, :upcoming_meetings
    assert_not_includes registered, :how_to_participate
  end

  test "BrandingConfigurator applies national COPARMEX identity, homepage blocks, and official Querétaro info" do
    Coparmex::BrandingConfigurator.call(@organization)
    @organization.reload
    @qro_assembly.reload

    assert_equal Coparmex::BrandingConfigurator::COLORS, @organization.colors
    assert_nil @organization.twitter_handler
    assert_nil @organization.facebook_handler
    assert @organization.logo.attached?
    assert @organization.favicon.attached?
    assert @organization.official_img_footer.attached?

    published_blocks = Decidim::ContentBlock.published.for_scope(:homepage, organization: @organization)
    assert_equal Coparmex::BrandingConfigurator::ACTIVE_HOMEPAGE_BLOCKS, published_blocks.pluck(:manifest_name)

    hero = published_blocks.find_by!(manifest_name: "hero")
    assert_equal "Portal de Votaciones COPARMEX", hero.settings.welcome_text["es"]
    assert_equal "Elegir mi estado", hero.settings.cta_button_text["es"]
    assert_equal "/assemblies", hero.settings.cta_button_path["es"]
    assert hero.images_container.background_image.attached?

    states = published_blocks.find_by!(manifest_name: "highlighted_assemblies")
    assert_equal Coparmex::BrandingConfigurator::HOMEPAGE_MAX_STATES, states.settings.max_results

    assert_equal "Querétaro", @qro_assembly.title["es"]
    assert_equal "Centro Empresarial de Querétaro · COPARMEX", @qro_assembly.subtitle["es"]
    assert_includes @qro_assembly.description["es"], "coparmexqro.org"
    assert @qro_assembly.hero_image.attached?
    assert @qro_assembly.promoted?
  end

  test "BrandingConfigurator is idempotent when called multiple times" do
    Coparmex::BrandingConfigurator.call(@organization)
    assert_nothing_raised { Coparmex::BrandingConfigurator.call(@organization) }

    published_blocks = Decidim::ContentBlock.published.for_scope(:homepage, organization: @organization)
    assert_equal Coparmex::BrandingConfigurator::ACTIVE_HOMEPAGE_BLOCKS, published_blocks.pluck(:manifest_name)
  end

  test "Spanish locale uses state-selection homepage copy" do
    I18n.with_locale(:es) do
      assert_equal "Elige tu estado", I18n.t("decidim.assemblies.pages.home.highlighted_assemblies.active_spaces")
      assert_equal "Ver todos los estados", I18n.t("decidim.assemblies.pages.home.highlighted_assemblies.see_all_spaces")
      assert_equal "COPARMEX", I18n.t("layouts.decidim.footer.decidim_title")
      assert_equal "Cómo participar en una votación", I18n.t("decidim.coparmex.home.voting_process.title")
    end
  end
end

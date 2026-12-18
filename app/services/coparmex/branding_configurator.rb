# frozen_string_literal: true

module Coparmex
  # Applies official national COPARMEX branding (logo, favicon, blue palette),
  # configures the state-focused informational homepage layout, and enriches
  # the Querétaro state space with official COPARMEX Querétaro information.
  # Safe to run repeatedly on both local and fresh production databases.
  class BrandingConfigurator
    ASSETS_DIR = Rails.root.join("app/packs/images/coparmex")

    COLORS = {
      "primary" => "#232D69",
      "secondary" => "#3251A3",
      "tertiary" => "#3370B7"
    }.freeze

    ORGANIZATION_NAME = {
      "es" => "Portal de Votaciones COPARMEX",
      "en" => "COPARMEX Voting Portal"
    }.freeze

    ORGANIZATION_DESCRIPTION = {
      "es" => <<~HTML.squish,
        <p>Plataforma oficial de votaciones por estado de la Confederación Patronal de la República Mexicana (COPARMEX).
        Selecciona tu Centro Empresarial para consultar y participar en las elecciones activas.</p>
      HTML
      "en" => <<~HTML.squish
        <p>Official state voting platform of the Mexican Employers' Confederation (COPARMEX).
        Select your state business center to view and participate in active elections.</p>
      HTML
    }.freeze

    HERO_SETTINGS = {
      "welcome_text" => {
        "es" => "Portal de Votaciones COPARMEX",
        "en" => "COPARMEX Voting Portal"
      },
      "cta_button_text" => {
        "es" => "Elegir mi estado",
        "en" => "Choose my state"
      },
      "cta_button_path" => {
        "es" => "/assemblies",
        "en" => "/assemblies"
      }
    }.freeze

    ACTIVE_HOMEPAGE_BLOCKS = %w(
      hero
      highlighted_assemblies
      coparmex_voting_process
      coparmex_institutional_trust
      coparmex_help_faq
    ).freeze

    FAKER_SOCIAL_HANDLERS = %w(street pug vice selfies poutine).freeze
    QUERETARO_SLUGS = %w(qro queretaro).freeze

    QUERETARO_ATTRIBUTES = {
      title: {
        "es" => "Querétaro",
        "en" => "Queretaro"
      },
      subtitle: {
        "es" => "Centro Empresarial de Querétaro · COPARMEX",
        "en" => "Queretaro Business Center · COPARMEX"
      },
      short_description: {
        "es" => <<~HTML.squish,
          <p>Comunidad empresarial independiente que representa y respalda a socios y MiPymes de Querétaro.
          Consulta y participa en las votaciones activas de tu centro.</p>
        HTML
        "en" => "<p>Independent business community representing members and SMEs in Queretaro. View and participate in active elections for your local center.</p>"
      },
      description: {
        "es" => <<~HTML.squish,
          <p><strong>COPARMEX Querétaro</strong> (Centro Empresarial de Querétaro) forma parte de la red nacional de la Confederación Patronal de la República Mexicana, sindicato patronal independiente, apartidista y de afiliación voluntaria fundado en 1929.</p>
          <p>Su misión es unir, representar, defender y promover los intereses del sector empresarial queretano, impulsando la competitividad, el Estado de derecho, el fortalecimiento de las MiPymes y el desarrollo sostenible con inclusión y justicia social.</p>
          <p>A través de sus <strong>Comisiones de Trabajo</strong> especializadas (Agua, Educación, Emprendimiento, Jóvenes Empresarios, Fiscal, Laboral, Seguridad y Turismo, entre otras), las empresas socias analizan propuestas técnicas y participan en la toma de decisiones del Centro Empresarial.</p>
          <p><strong>Sede:</strong> Av. Fray Luis de León, Fraccionamiento Centro Sur, Santiago de Querétaro, Qro. · <strong>Sitio oficial:</strong> <a href="https://coparmexqro.org/" target="_blank" rel="noopener noreferrer">coparmexqro.org</a></p>
        HTML
        "en" => <<~HTML.squish
          <p><strong>COPARMEX Queretaro</strong> (Centro Empresarial de Querétaro) is part of the national network of the Mexican Employers' Confederation, an independent, non-partisan employers' organization founded in 1929.</p>
          <p>It represents local businesses and SMEs across Queretaro through specialized work commissions covering Water, Education, Entrepreneurship, Young Entrepreneurs, Tax, Labor, Security, and Tourism.</p>
          <p><strong>Location:</strong> Av. Fray Luis de León, Centro Sur, Santiago de Querétaro · <strong>Official site:</strong> <a href="https://coparmexqro.org/" target="_blank" rel="noopener noreferrer">coparmexqro.org</a></p>
        HTML
      }
    }.freeze

    def self.call(organization = Decidim::Organization.first)
      new(organization).call
    end

    def initialize(organization)
      @organization = organization
    end

    def call
      raise ArgumentError, "No Decidim::Organization found" unless @organization

      ActiveRecord::Base.transaction do
        configure_organization!
        configure_homepage_blocks!
        configure_queretaro_state!
      end

      @organization
    end

    private

    def configure_organization!
      @organization.name = @organization.name.to_h.merge(ORGANIZATION_NAME)
      @organization.description = @organization.description.to_h.merge(ORGANIZATION_DESCRIPTION)
      @organization.colors = COLORS
      @organization.official_url = "https://coparmex.org.mx" if @organization.official_url.blank?
      clear_seed_social_handlers!

      attach_file(@organization.logo, "logo.png", "image/png")
      attach_file(@organization.favicon, "favicon.png", "image/png")
      attach_file(@organization.official_img_footer, "logo-white.png", "image/png")

      @organization.save!
    end

    def clear_seed_social_handlers!
      Decidim::Organization::SOCIAL_HANDLERS.each do |handler|
        attr = "#{handler}_handler"
        @organization.public_send("#{attr}=", nil) if FAKER_SOCIAL_HANDLERS.include?(@organization.public_send(attr))
      end
    end

    def configure_homepage_blocks!
      scope = Decidim::ContentBlock.where(organization: @organization, scope_name: :homepage)
      scope.where.not(manifest_name: ACTIVE_HOMEPAGE_BLOCKS).update_all(published_at: nil, weight: nil) # rubocop:disable Rails/SkipsModelValidations

      now = Time.current

      hero = scope.find_or_initialize_by(manifest_name: "hero")
      hero.weight = 1
      hero.published_at ||= now
      hero.settings = hero.read_attribute(:settings).to_h.stringify_keys.merge(HERO_SETTINGS)
      hero.save!
      attach_hero_background!(hero)

      states = scope.find_or_initialize_by(manifest_name: "highlighted_assemblies")
      states.weight = 2
      states.published_at ||= now
      states.settings = { "max_results" => 32 }
      states.save!

      %w(coparmex_voting_process coparmex_institutional_trust coparmex_help_faq).each_with_index do |manifest_name, index|
        block = scope.find_or_initialize_by(manifest_name:)
        block.weight = index + 3
        block.published_at ||= now
        block.save!
      end
    end

    def attach_hero_background!(hero)
      path = ASSETS_DIR.join("hero-queretaro.jpg")
      raise "Missing branding asset: #{path}" unless File.exist?(path)

      hero.images_container.background_image = {
        io: StringIO.new(File.binread(path)),
        filename: "hero-queretaro.jpg",
        content_type: "image/jpeg"
      }
      hero.save!
    end

    def configure_queretaro_state!
      path = ASSETS_DIR.join("queretaro-plaza-armas.jpg")

      Decidim::Assembly.where(organization: @organization, slug: QUERETARO_SLUGS).find_each do |assembly|
        attach_file(assembly.hero_image, "queretaro-plaza-armas.jpg", "image/jpeg") if File.exist?(path) && !assembly.hero_image.attached?

        assembly.update!(
          title: assembly.title.to_h.merge(QUERETARO_ATTRIBUTES[:title]),
          subtitle: assembly.subtitle.to_h.merge(QUERETARO_ATTRIBUTES[:subtitle]),
          short_description: assembly.short_description.to_h.merge(QUERETARO_ATTRIBUTES[:short_description]),
          description: assembly.description.to_h.merge(QUERETARO_ATTRIBUTES[:description]),
          promoted: true
        )

        attach_assembly_hero_block_image!(assembly, path) if File.exist?(path)
      end
    end

    def attach_assembly_hero_block_image!(assembly, path)
      hero_block = Decidim::ContentBlock.find_by(
        organization: @organization,
        scope_name: :assembly_homepage,
        scoped_resource_id: assembly.id,
        manifest_name: "hero"
      )
      return unless hero_block
      return if hero_block.images_container.background_image.attached?

      hero_block.images_container.background_image = {
        io: StringIO.new(File.binread(path)),
        filename: "queretaro-plaza-armas.jpg",
        content_type: "image/jpeg"
      }
      hero_block.save!
    end

    def attach_file(attachment, filename, content_type)
      path = ASSETS_DIR.join(filename)
      raise "Missing branding asset: #{path}" unless File.exist?(path)

      attachment.attach(
        io: StringIO.new(File.binread(path)),
        filename:,
        content_type:
      )
    end
  end
end

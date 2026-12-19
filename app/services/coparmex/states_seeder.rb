# frozen_string_literal: true

require "yaml"

module Coparmex
  # Populates all 32 federal entities of Mexico as Decidim::Assembly spaces
  # with official COPARMEX center details and stock landmark imagery, and
  # removes pregenerated Decidim Faker seed data (dummy spaces, taxonomies,
  # static pages, placeholder locales, and synthetic seed users).
  # Safe to run repeatedly; preserves existing real elections and state admins.
  class StatesSeeder
    CATALOG_PATH = Rails.root.join("config/data/coparmex_states.yml")
    ASSETS_DIR = Rails.root.join("app/packs/images/coparmex")
    FEATURED_SLUGS = %w(qro ciudad-de-mexico jalisco nuevo-leon puebla yucatan).freeze

    DEFAULT_TARGET = {
      "es" => "Empresas socias, consejeros y padrón autorizado de COPARMEX en la entidad",
      "en" => "Member companies, board members, and authorized COPARMEX voters in the state"
    }.freeze

    DEFAULT_PARTICIPATORY_SCOPE = {
      "es" => "Elecciones de Presidencia, Consejo Directivo y consultas del Centro Empresarial",
      "en" => "Presidency and Board elections as well as Business Center consultations"
    }.freeze

    DEFAULT_PARTICIPATORY_STRUCTURE = {
      "es" => "Votación electrónica confidencial con validación de correo mediante padrón CSV autorizado (1 voto por socio)",
      "en" => "Confidential online voting with email validation against an authorized CSV voter roll (1 vote per member)"
    }.freeze

    FAKER_USER_EMAIL_PATTERNS = [
      "vote-author-%@example.org",
      "amendment-author-%@example.org",
      "meeting-registered-user-%@example.org",
      "survey-%@example.org",
      "participatory_process_%@example.org",
      "assembly_%@example.org",
      "locked_user@example.org"
    ].freeze

    STATIC_PAGE_UPDATES = {
      "help" => {
        title: {
          "es" => "¿Cómo funciona el Portal de Votaciones COPARMEX?",
          "en" => "How does the COPARMEX Voting Portal work?"
        },
        content: {
          "es" => <<~HTML.squish,
            <p>En el <strong>Portal de Votaciones COPARMEX</strong> las empresas socias de cada Centro Empresarial pueden consultar y participar en las elecciones activas de su entidad.</p>
            <p>Cada estado cuenta con su propio espacio independiente, padrón CSV verificado por elección y administración autónoma por Centro Empresarial.</p>
            <p>Para participar, selecciona tu estado en el directorio principal, ingresa a la votación vigente y valida tu correo electrónico registrado en el padrón autorizado.</p>
          HTML
          "en" => <<~HTML.squish
            <p>On the <strong>COPARMEX Voting Portal</strong>, member businesses of each state Business Center can view and participate in active elections in their state.</p>
            <p>Each state maintains its own independent space, verified CSV voter roll per election, and local administration.</p>
          HTML
        }
      },
      "assemblies" => {
        title: {
          "es" => "¿Qué son los estados?",
          "en" => "What are the state spaces?"
        },
        content: {
          "es" => <<~HTML.squish,
            <p>Cada <strong>estado</strong> representa la sede o red estatal de Centros Empresariales de la Confederación Patronal de la República Mexicana (COPARMEX).</p>
            <p>Dentro de cada estado encontrarás la información oficial de su Centro Empresarial, sus comisiones de trabajo y las votaciones electrónicas vigentes.</p>
          HTML
          "en" => <<~HTML.squish
            <p>Each <strong>state</strong> represents the state Business Center network of the Mexican Employers' Confederation (COPARMEX).</p>
            <p>Inside each state you can review official Business Center details and participate in active online elections.</p>
          HTML
        }
      },
      "terms-of-service" => {
        title: {
          "es" => "Términos y condiciones de uso",
          "en" => "Terms of service"
        },
        content: {
          "es" => <<~HTML.squish,
            <p>El acceso y uso del <strong>Portal de Votaciones COPARMEX</strong> está destinado a empresas socias, consejeros y personas autorizadas en el padrón electoral correspondiente a cada Centro Empresarial.</p>
            <p>Cada votación valida la elegibilidad mediante el correo electrónico incluido en el censo CSV autorizado por el Centro Empresarial convocante, garantizando un voto único por persona autorizada y la confidencialidad del sentido del voto frente a otros participantes.</p>
            <p>Para dudas sobre el padrón o el uso de la plataforma, contacta directamente a tu Centro Empresarial local o consulta <a href="https://coparmex.org.mx" target="_blank" rel="noopener noreferrer">coparmex.org.mx</a>.</p>
          HTML
          "en" => <<~HTML.squish
            <p>Access to the <strong>COPARMEX Voting Portal</strong> is intended for member companies, board members, and individuals authorized in each Business Center's election roll.</p>
            <p>Eligibility is verified against the CSV voter roll authorized for each election, ensuring one unique vote per authorized participant.</p>
          HTML
        }
      }
    }.freeze

    def self.call(organization = Decidim::Organization.first, clean_fake: true)
      new(organization, clean_fake:).call
    end

    def self.catalog
      @catalog ||= YAML.load_file(CATALOG_PATH)
    end

    def initialize(organization, clean_fake: true)
      @organization = organization
      @clean_fake = clean_fake
    end

    def call
      raise ArgumentError, "No Decidim::Organization found" unless @organization

      clean_fake_data! if @clean_fake
      assemblies = seed_states!
      clean_orphaned_records! if @clean_fake

      assemblies
    end

    private

    def catalog
      self.class.catalog
    end

    def allowed_slugs
      @allowed_slugs ||= catalog.flat_map { |s| [s["slug"], *Array(s["legacy_slugs"])] }.uniq
    end

    def clean_fake_data!
      clean_organization_locales!
      remove_fake_participatory_processes!
      remove_fake_assemblies!
      remove_fake_taxonomies!
      clean_static_pages!
      remove_fake_users!
      clean_placeholder_announcements!
    end

    def clean_organization_locales!
      locales = @organization.available_locales.presence || %w(es en)
      @organization.name = @organization.name.to_h.slice(*locales)
      @organization.short_name = { "es" => "COPARMEX", "en" => "COPARMEX" }
      @organization.description = @organization.description.to_h.slice(*locales)
      @organization.save!
    end

    def remove_fake_participatory_processes!
      Decidim::ParticipatoryProcess.where(organization: @organization).find_each do |process|
        destroy_participatory_space!(process)
      end

      Decidim::ParticipatoryProcessGroup.where(organization: @organization).find_each(&:destroy!)
    end

    def remove_fake_assemblies!
      fake_assemblies = Decidim::Assembly.where(organization: @organization).where.not(slug: allowed_slugs)

      # Destroy child assemblies first to satisfy parent_id foreign key constraints.
      fake_assemblies.where.not(parent_id: nil).find_each { |assembly| destroy_participatory_space!(assembly) }
      fake_assemblies.where(parent_id: nil).find_each { |assembly| destroy_participatory_space!(assembly) }
    end

    def destroy_participatory_space!(space)
      # Clear dependent logs, follows, content blocks, roles, attachments, and components first
      # so Decidim's restrictive FKs never block cleanup of Faker seed spaces.
      Decidim::Follow.where(followable: space).delete_all
      Decidim::ContentBlock.where(organization: @organization, scoped_resource_id: space.id).destroy_all
      Decidim::Attachment.where(attached_to: space).destroy_all
      Decidim::AttachmentCollection.where(collection_for: space).destroy_all if defined?(Decidim::AttachmentCollection)

      if space.is_a?(Decidim::Assembly)
        Decidim::AssemblyUserRole.where(assembly: space).delete_all
        Decidim::AssemblyMember.where(assembly: space).delete_all if defined?(Decidim::AssemblyMember)
      elsif space.is_a?(Decidim::ParticipatoryProcess)
        Decidim::ParticipatoryProcessUserRole.where(participatory_process: space).delete_all
      end

      space.components.find_each { |component| destroy_component_tree!(component) }
      Decidim::SearchableResource.where(resource_type: space.class.name, resource_id: space.id).delete_all
      Decidim::ActionLog.where(participatory_space: space).delete_all
      Decidim::ActionLog.where(resource: space).delete_all

      space.destroy!
    end

    def destroy_component_tree!(component)
      if defined?(Decidim::Comments::Comment)
        Decidim::Comments::Comment.where(
          decidim_root_commentable_type: component_resource_types(component),
          decidim_root_commentable_id: component_resource_ids(component)
        ).delete_all
      end

      Decidim::ActionLog.where(component:).delete_all
      Decidim::SearchableResource.where(decidim_participatory_space_id: component.participatory_space_id,
                                        decidim_participatory_space_type: component.participatory_space_type).delete_all

      # Delete module-specific records attached to this component before destroying the component.
      destroy_component_records!(component)
      component.destroy!
    end

    def component_resource_types(_component)
      %w(
        Decidim::Proposals::Proposal
        Decidim::Debates::Debate
        Decidim::Meetings::Meeting
        Decidim::Blogs::Post
        Decidim::Accountability::Result
        Decidim::Budgets::Project
      )
    end

    def component_resource_ids(component)
      component_models.flat_map do |klass|
        klass.where(decidim_component_id: component.id).pluck(:id)
      rescue StandardError
        []
      end.uniq
    end

    def component_models
      %w(
        Decidim::Elections::Election
        Decidim::Proposals::Proposal
        Decidim::Debates::Debate
        Decidim::Meetings::Meeting
        Decidim::Blogs::Post
        Decidim::Pages::Page
        Decidim::Accountability::Result
        Decidim::Accountability::Status
        Decidim::Budgets::Budget
        Decidim::Surveys::Survey
        Decidim::Sortitions::Sortition
      ).filter_map(&:safe_constantize)
    end

    def destroy_component_records!(component)
      component_models.each do |klass|
        next unless klass.column_names.include?("decidim_component_id")

        klass.where(decidim_component_id: component.id).find_each do |record|
          Decidim::Attachment.where(attached_to: record).destroy_all
          Decidim::Follow.where(followable: record).delete_all
          Decidim::ActionLog.where(resource: record).delete_all
          Decidim::SearchableResource.where(resource_type: klass.name, resource_id: record.id).delete_all
          Decidim::Comments::Comment.where(decidim_root_commentable_type: klass.name, decidim_root_commentable_id: record.id).delete_all if defined?(Decidim::Comments::Comment)
          Decidim::Coauthorship.where(coauthorable: record).delete_all if defined?(Decidim::Coauthorship)
          Decidim::Endorsement.where(resource: record).delete_all if defined?(Decidim::Endorsement)
          Decidim::Amendment.where(amendable: record).delete_all if defined?(Decidim::Amendment)
          Decidim::Amendment.where(emendation: record).delete_all if defined?(Decidim::Amendment)
          record.destroy!
        rescue ActiveRecord::InvalidForeignKey
          record.delete
        end
      end
    end

    def remove_fake_taxonomies!
      return unless defined?(Decidim::Taxonomy)

      Decidim::Taxonomization.joins(:taxonomy).where(decidim_taxonomies: { decidim_organization_id: @organization.id }).delete_all if defined?(Decidim::Taxonomization)
      if defined?(Decidim::TaxonomyFilter)
        filter_ids = Decidim::TaxonomyFilter.joins(:root_taxonomy).where(decidim_taxonomies: { decidim_organization_id: @organization.id }).pluck(:id)
        Decidim::TaxonomyFilterItem.where(taxonomy_filter_id: filter_ids).delete_all if defined?(Decidim::TaxonomyFilterItem)
        Decidim::TaxonomyFilter.where(id: filter_ids).delete_all
      end

      # Remove children before parents so parent_id FK stays valid.
      loop do
        leaves = Decidim::Taxonomy.where(organization: @organization)
                                  .where.not(id: Decidim::Taxonomy.where(organization: @organization).where.not(parent_id: nil).select(:parent_id))
        break if leaves.empty?

        leaves.delete_all
      end
    end

    def clean_static_pages!
      Decidim::StaticPageTopic.where(organization: @organization).find_each do |topic|
        topic.update!(
          title: { "es" => "Información general", "en" => "General information" },
          description: {
            "es" => "Consulta guías y preguntas clave sobre el Portal de Votaciones COPARMEX.",
            "en" => "Read guides and key questions about the COPARMEX Voting Portal."
          }
        )
      end

      STATIC_PAGE_UPDATES.each do |slug, attrs|
        page = Decidim::StaticPage.find_by(organization: @organization, slug:)
        next unless page

        page.update!(title: attrs[:title], content: attrs[:content])
      end

      # Remove unused Participatory Processes help page (processes are hidden in this portal).
      Decidim::StaticPage.where(organization: @organization, slug: "participatory_processes").destroy_all

      return unless defined?(Decidim::ContextualHelpSection)

      Decidim::ContextualHelpSection.where(organization: @organization, section_id: "participatory_processes").delete_all
      assemblies_help = Decidim::ContextualHelpSection.find_or_initialize_by(
        organization: @organization,
        section_id: "assemblies"
      )
      assemblies_help.update!(
        content: {
          "es" => <<~HTML.squish,
            <p>Cada <strong>estado</strong> representa la red estatal de Centros Empresariales de COPARMEX.
            Selecciona tu entidad para consultar su información oficial y participar en las votaciones activas.</p>
          HTML
          "en" => <<~HTML.squish
            <p>Each <strong>state</strong> represents COPARMEX's state Business Center network.
            Select your state to view official information and participate in active elections.</p>
          HTML
        }
      )
    end

    def remove_fake_users!
      protected_user_ids = Decidim::AssemblyUserRole.distinct.pluck(:decidim_user_id)

      FAKER_USER_EMAIL_PATTERNS.each do |pattern|
        Decidim::User.where(organization: @organization, admin: false)
                     .where("email LIKE ?", pattern)
                     .where.not(id: protected_user_ids)
                     .find_each do |user|
          Decidim::Follow.where(decidim_user_id: user.id).delete_all
          Decidim::ActionLog.where(user:).delete_all
          Decidim::Notification.where(decidim_user_id: user.id).delete_all if defined?(Decidim::Notification)
          Decidim::SearchableResource.where(resource_type: "Decidim::User", resource_id: user.id).delete_all
          Decidim::Coauthorship.where(decidim_author_type: "Decidim::UserBaseEntity", decidim_author_id: user.id).delete_all if defined?(Decidim::Coauthorship)
          user.destroy!
        rescue ActiveRecord::InvalidForeignKey
          # Keep user row if an unrelated audit table still references it.
          next
        end
      end
    end

    def clean_placeholder_announcements!
      Decidim::Component.where(manifest_name: "elections").find_each do |component|
        raw = component.read_attribute(:settings).to_h.deep_dup
        changed = false

        %w(global default_step).each do |section|
          next unless raw[section].is_a?(Hash)

          %w(announcement_es announcement_en).each do |key|
            if placeholder_html?(raw[section][key])
              raw[section][key] = ""
              changed = true
            end
          end

          next unless raw[section]["announcement"].is_a?(Hash)

          raw[section]["announcement"].each do |locale, val|
            if placeholder_html?(val)
              raw[section]["announcement"][locale] = ""
              changed = true
            end
          end
        end

        component.update_column(:settings, raw) if changed # rubocop:disable Rails/SkipsModelValidations
      end
    end

    def placeholder_html?(value)
      return false if value.blank?

      ActionController::Base.helpers.strip_tags(value.to_s).strip.match?(%r{\A/+\z})
    end

    def seed_states!
      catalog.each_with_index.map do |entry, index|
        upsert_state!(entry, weight: index + 1)
      end
    end

    def upsert_state!(entry, weight:)
      candidate_slugs = [entry["slug"], *Array(entry["legacy_slugs"])]
      assembly = Decidim::Assembly.where(organization: @organization, slug: candidate_slugs).first
      assembly ||= Decidim::Assembly.new(organization: @organization, slug: entry["slug"])

      slug = entry.fetch("slug")
      featured_index = FEATURED_SLUGS.index(slug)
      promoted = !featured_index.nil?
      effective_weight = promoted ? featured_index : weight + FEATURED_SLUGS.size

      attrs = {
        title: entry.fetch("title"),
        subtitle: entry.fetch("subtitle"),
        short_description: entry.fetch("short_description"),
        description: entry.fetch("description"),
        developer_group: entry["developer_group"],
        local_area: entry["local_area"],
        meta_scope: entry["meta_scope"],
        target: entry["target"] || DEFAULT_TARGET,
        participatory_scope: entry["participatory_scope"] || DEFAULT_PARTICIPATORY_SCOPE,
        participatory_structure: entry["participatory_structure"] || DEFAULT_PARTICIPATORY_STRUCTURE,
        purpose_of_action: entry["purpose_of_action"],
        internal_organisation: entry["internal_organisation"],
        composition: entry["composition"],
        special_features: entry["special_features"],
        weight: effective_weight,
        promoted:,
        access_mode: :open,
        published_at: assembly.published_at || Time.current
      }
      attrs[:creation_date] = Date.parse(entry["creation_date"]) if entry["creation_date"].present?

      assembly.assign_attributes(attrs)
      attach_state_image!(assembly, entry.fetch("image"))
      assembly.save!

      ensure_assembly_content_blocks!(assembly, entry.fetch("image"))
      ensure_elections_component!(assembly)
      assembly.try_update_index_for_search_resource if assembly.respond_to?(:try_update_index_for_search_resource)

      assembly
    end

    def attach_state_image!(assembly, relative_path)
      path = ASSETS_DIR.join(relative_path)
      raise "Missing state image asset: #{path}" unless File.exist?(path)

      filename = File.basename(path)
      return if assembly.hero_image.attached? && assembly.hero_image.filename.to_s == filename

      assembly.hero_image.attach(
        io: StringIO.new(File.binread(path)),
        filename:,
        content_type: "image/jpeg"
      )
    end

    def ensure_assembly_content_blocks!(assembly, relative_path)
      scope = Decidim::ContentBlock.where(
        organization: @organization,
        scope_name: :assembly_homepage,
        scoped_resource_id: assembly.id
      )
      Decidim::ContentBlocksCreator.new(assembly).create_default! if scope.empty?

      hero_block = scope.find_by(manifest_name: "hero")
      return unless hero_block

      path = ASSETS_DIR.join(relative_path)
      return unless File.exist?(path)

      filename = File.basename(path)
      current_bg = hero_block.images_container.background_image
      return if current_bg.attached? && current_bg.filename.to_s == filename

      hero_block.images_container.background_image = {
        io: StringIO.new(File.binread(path)),
        filename:,
        content_type: "image/jpeg"
      }
      hero_block.save!
    end

    def ensure_elections_component!(assembly)
      return if assembly.components.exists?(manifest_name: "elections")

      Decidim::Component.create!(
        participatory_space: assembly,
        manifest_name: "elections",
        name: { "es" => "Elecciones", "en" => "Elections" },
        published_at: Time.current
      )
    end

    def clean_orphaned_records!
      valid_assembly_ids = Decidim::Assembly.where(organization: @organization).pluck(:id)

      # Remove searchable entries for non-existent spaces or disabled modules.
      Decidim::SearchableResource.where(organization: @organization)
                                 .where.not(resource_type: %w(Decidim::Assembly Decidim::Elections::Election Decidim::User))
                                 .delete_all
      Decidim::SearchableResource.where(organization: @organization, resource_type: "Decidim::Assembly")
                                 .where.not(resource_id: valid_assembly_ids)
                                 .delete_all

      # Delete comments whose root commentable resource no longer exists.
      return unless defined?(Decidim::Comments::Comment)

      Decidim::Comments::Comment.where(decidim_participatory_space_type: "Decidim::ParticipatoryProcess").delete_all
      Decidim::Comments::Comment.where(decidim_participatory_space_type: "Decidim::Assembly")
                                .where.not(decidim_participatory_space_id: valid_assembly_ids)
                                .delete_all
    end
  end
end

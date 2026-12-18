# frozen_string_literal: true

require "test_helper"

class Phase2StateModelTest < ActiveSupport::TestCase
  setup do
    @organization = Decidim::Organization.create!(
      name: { "es" => "Coparmex Test", "en" => "Coparmex Test" },
      host: "test-#{SecureRandom.hex(4)}.lvh.me",
      default_locale: "es",
      available_locales: %w(es en),
      reference_prefix: "CT",
      tos_version: Time.current
    )

    @org_admin = Decidim::User.create!(
      organization: @organization,
      email: "owner-#{SecureRandom.hex(4)}@example.org",
      name: "Org Admin",
      nickname: "owner_#{SecureRandom.hex(4)}",
      password: "decidim123456789",
      password_confirmation: "decidim123456789",
      confirmed_at: Time.current,
      tos_agreement: true,
      accepted_tos_version: @organization.tos_version,
      admin: true,
      admin_terms_accepted_at: Time.current
    )

    @state_admin = Decidim::User.create!(
      organization: @organization,
      email: "state-#{SecureRandom.hex(4)}@example.org",
      name: "State Admin",
      nickname: "state_#{SecureRandom.hex(4)}",
      password: "decidim123456789",
      password_confirmation: "decidim123456789",
      confirmed_at: Time.current,
      tos_agreement: true,
      accepted_tos_version: @organization.tos_version,
      admin: false,
      admin_terms_accepted_at: Time.current
    )

    @assembly = Decidim::Assembly.create!(
      organization: @organization,
      title: { "es" => "Querétaro", "en" => "Queretaro" },
      subtitle: { "es" => "Cámara estatal", "en" => "State chamber" },
      short_description: { "es" => "Descripción corta", "en" => "Short description" },
      description: { "es" => "Descripción completa", "en" => "Full description" },
      slug: "queretaro-#{SecureRandom.hex(3)}",
      published_at: Time.current
    )

    Decidim::AssemblyUserRole.create!(
      user: @state_admin,
      assembly: @assembly,
      role: "admin"
    )
  end

  test "Spanish locale renames Assemblies to Estados" do
    I18n.with_locale(:es) do
      assert_equal "Estados", I18n.t("decidim.menu.assemblies")
      assert_equal "Estados", I18n.t("decidim.admin.menu.assemblies")
      assert_equal "Nuevo estado", I18n.t("decidim.admin.actions.new_assembly")
      assert_equal "Estado", I18n.t("activerecord.models.decidim/assembly.one")
      assert_equal "Estados", I18n.t("activerecord.models.decidim/assembly.other")
    end
  end

  test "Assembly Admin cannot create, delete, or manage trash for components" do
    [:create, :destroy, :soft_delete, :manage_trash, :restore].each do |action|
      assert_not assembly_allowed?(@state_admin, action, :component),
                 "Expected Assembly Admin to be denied :#{action} on :component"
    end
  end

  test "Assembly Admin can read, update, publish, and unpublish existing components" do
    [:read, :update, :publish, :unpublish].each do |action|
      assert assembly_allowed?(@state_admin, action, :component),
             "Expected Assembly Admin to be allowed :#{action} on :component"
    end
  end

  test "Organization Admin retains full component permissions" do
    [:create, :destroy, :soft_delete, :manage_trash, :restore, :read, :update].each do |action|
      assert assembly_allowed?(@org_admin, action, :component),
             "Expected Organization Admin to be allowed :#{action} on :component"
    end
  end

  test "Assembly Admin cannot access global moderations or newsletters" do
    assert_not admin_allowed?(@state_admin, :read, :global_moderation)
    assert_not admin_allowed?(@state_admin, :index, :newsletter)
    assert_not admin_allowed?(@state_admin, :create, :newsletter)

    assert admin_allowed?(@org_admin, :read, :global_moderation)
    assert admin_allowed?(@org_admin, :index, :newsletter)
  end

  test "Assembly Admin cannot access attachments, moderations, or members tabs" do
    @assembly.update!(has_members: true)

    [:attachment, :attachment_collection, :moderation, :space_member].each do |subject|
      assert_not assembly_allowed?(@state_admin, :read, subject),
                 "Expected Assembly Admin to be denied :read on :#{subject}"
      assert assembly_allowed?(@org_admin, :read, subject),
             "Expected Organization Admin to be allowed :read on :#{subject}"
    end

    assert assembly_allowed?(@state_admin, :create, :editor_image)
  end

  test "Spanish locale uses Administrador instead of Administradora" do
    I18n.with_locale(:es) do
      assert_equal "Administrador", I18n.t("decidim.admin.titles.panel")
      assert_equal "Administrador", I18n.t("decidim.admin.models.assembly_user_role.roles.admin")
      assert_equal "Añadir administrador", I18n.t("decidim.admin.actions.new_assembly_user_role")
      assert_equal "Administradores", I18n.t("decidim.admin.menu.admins")
      assert_equal "Administrador", I18n.t("decidim.admin.models.user.fields.roles.admin")
    end
  end

  test "AssembliesController collection only lists assigned states for Assembly Admin" do
    other_assembly = Decidim::Assembly.create!(
      organization: @organization,
      title: { "es" => "Jalisco", "en" => "Jalisco" },
      subtitle: { "es" => "Otra cámara", "en" => "Other chamber" },
      short_description: { "es" => "Corta", "en" => "Short" },
      description: { "es" => "Completa", "en" => "Full" },
      slug: "jalisco-#{SecureRandom.hex(3)}",
      published_at: Time.current
    )

    state_admin = @state_admin
    state_controller = Decidim::Assemblies::Admin::AssembliesController.new
    state_controller.define_singleton_method(:current_user) { state_admin }
    assert_equal [@assembly.id], state_controller.send(:collection).pluck(:id)

    org_admin = @org_admin
    org_controller = Decidim::Assemblies::Admin::AssembliesController.new
    org_controller.define_singleton_method(:current_user) { org_admin }
    org_ids = org_controller.send(:collection).pluck(:id)
    assert_includes org_ids, @assembly.id
    assert_includes org_ids, other_assembly.id
  end

  test "Assembly Admin retains Elections admin permissions" do
    component = Decidim::Component.create!(
      participatory_space: @assembly,
      manifest_name: :elections,
      name: { "es" => "Elecciones", "en" => "Elections" },
      published_at: Time.current
    )
    election = Decidim::Elections::Election.create!(
      component:,
      title: { "es" => "Votación 2026", "en" => "Vote 2026" },
      description: { "es" => "Prueba", "en" => "Test" },
      census_manifest: "internal_users"
    )

    assert election_admin_allowed?(@state_admin, :create, :election, election:)
    assert election_admin_allowed?(@state_admin, :read, :election, election:)
    assert election_admin_allowed?(@state_admin, :update, :election, election:)
    assert election_admin_allowed?(@state_admin, :update, :election_question, election:)
    assert election_admin_allowed?(@state_admin, :edit, :census, election:)
    assert election_admin_allowed?(@state_admin, :update, :census, election:)
  end

  test "UpdateAssembly keeps title and slug unchanged for Assembly Admin" do
    original_title = @assembly.title
    original_slug = @assembly.slug

    form = build_assembly_form(
      user: @state_admin,
      title: { "es" => "Nombre Hackeado", "en" => "Hacked Name" },
      subtitle: { "es" => "Subtítulo nuevo", "en" => "New subtitle" },
      slug: "otro-slug"
    )

    outcome = nil
    Decidim::Assemblies::Admin::UpdateAssembly.call(form, @assembly) do
      on(:ok) { outcome = :ok }
      on(:invalid) { outcome = :invalid }
    end

    assert_equal :ok, outcome
    @assembly.reload
    assert_equal original_title, @assembly.title
    assert_equal original_slug, @assembly.slug
    assert_equal "Subtítulo nuevo", @assembly.subtitle["es"]
  end

  test "UpdateAssembly allows Organization Admin to change title and slug" do
    new_slug = "qro-oficial-#{SecureRandom.hex(3)}"
    form = build_assembly_form(
      user: @org_admin,
      title: { "es" => "Querétaro Oficial", "en" => "Queretaro Official" },
      subtitle: @assembly.subtitle,
      slug: new_slug
    )

    outcome = nil
    Decidim::Assemblies::Admin::UpdateAssembly.call(form, @assembly) do
      on(:ok) { outcome = :ok }
      on(:invalid) { outcome = :invalid }
    end

    assert_equal :ok, outcome
    @assembly.reload
    assert_equal "Querétaro Oficial", @assembly.title["es"]
    assert_equal new_slug, @assembly.slug
  end

  test "ControllerPatch strips title and slug changes for Assembly Admin" do
    state_admin = @state_admin
    assembly = @assembly
    controller = Decidim::Assemblies::Admin::AssembliesController.new
    controller.define_singleton_method(:current_user) { state_admin }
    controller.define_singleton_method(:current_assembly) { assembly }
    controller.params = ActionController::Parameters.new(
      slug: assembly.slug,
      assembly: {
        title_es: "Intento cambio",
        title_en: "Attempted change",
        slug: "slug-cambiado",
        subtitle_es: "Nuevo subtítulo"
      }
    )

    sanitized = controller.send(:assembly_params)
    assert_equal assembly.slug, sanitized["slug"]
    assert_equal assembly.title, sanitized["title"]
    assert_nil sanitized["title_es"]
    assert_nil sanitized["title_en"]
    assert_equal "Nuevo subtítulo", sanitized["subtitle_es"]
  end

  test "ControllerPatch preserves title and slug changes for Organization Admin" do
    org_admin = @org_admin
    assembly = @assembly
    controller = Decidim::Assemblies::Admin::AssembliesController.new
    controller.define_singleton_method(:current_user) { org_admin }
    controller.define_singleton_method(:current_assembly) { assembly }
    controller.params = ActionController::Parameters.new(
      slug: assembly.slug,
      assembly: {
        title_es: "Nuevo nombre oficial",
        slug: "nuevo-slug"
      }
    )

    result = controller.send(:assembly_params)
    assert_equal "nuevo-slug", result["slug"]
    assert_equal "Nuevo nombre oficial", result["title_es"]
  end

  private

  def assembly_allowed?(user, action, subject)
    permission_action = Decidim::PermissionAction.new(scope: :admin, action:, subject:)
    result = Decidim::Assemblies::Permissions.new(
      user,
      permission_action,
      current_participatory_space: @assembly
    ).permissions
    result.allowed?
  rescue Decidim::PermissionAction::PermissionNotSetError
    false
  end

  def admin_allowed?(user, action, subject)
    permission_action = Decidim::PermissionAction.new(scope: :admin, action:, subject:)
    result = Decidim::Admin::Permissions.new(
      user,
      permission_action,
      current_organization: @organization
    ).permissions
    result.allowed?
  rescue Decidim::PermissionAction::PermissionNotSetError
    false
  end

  def election_admin_allowed?(user, action, subject, election:)
    permission_action = Decidim::PermissionAction.new(scope: :admin, action:, subject:)
    result = Decidim::Elections::Permissions.new(
      user,
      permission_action,
      current_participatory_space: @assembly,
      election:
    ).permissions
    result.allowed?
  rescue Decidim::PermissionAction::PermissionNotSetError
    false
  end

  def build_assembly_form(user:, title:, subtitle:, slug:)
    Decidim::Assemblies::Admin::AssemblyForm.from_params(
      {
        title:,
        subtitle:,
        short_description: @assembly.short_description,
        description: @assembly.description,
        slug:,
        weight: @assembly.weight,
        access_mode: @assembly.access_mode
      },
      assembly_id: @assembly.id
    ).with_context(
      current_organization: @organization,
      current_user: user,
      assembly_id: @assembly.id
    )
  end
end

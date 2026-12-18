# frozen_string_literal: true

# Restrict state admins (Assembly Admin) to their assigned state's enabled
# modules: no creating/deleting components, no global moderations or
# newsletters, no internal tabs (members, attachments, moderations), and only
# their assigned states visible in the admin list.
module StateAdminComponentPermissions
  RESTRICTED_COMPONENT_ACTIONS = [:create, :destroy, :soft_delete, :manage_trash, :restore].freeze
  HIDDEN_STATE_ADMIN_SUBJECTS = [:attachment, :attachment_collection, :moderation, :space_member].freeze

  def user_can_read_members?
    return super if user.admin?
    return disallow! if permission_action.subject == :space_member && can_manage_assembly?(role: :admin)

    super
  end

  def assembly_admin_action?
    return false if user.admin?
    return false unless can_manage_assembly?(role: :admin)

    return disallow! if HIDDEN_STATE_ADMIN_SUBJECTS.include?(permission_action.subject)

    if permission_action.subject == :component &&
       RESTRICTED_COMPONENT_ACTIONS.include?(permission_action.action)
      return disallow!
    end

    super
  end
end

module StateAdminGlobalPermissions
  private

  def apply_global_moderations_permission_for_admin!
    return unless permission_action.subject == :global_moderation
    return super if user.admin?

    disallow!
  end

  def apply_newsletter_permissions_for_admin!
    return unless permission_action.subject == :newsletter
    return super if user.admin?

    disallow!
  end
end

module StateAdminAssembliesScope
  private

  def collection
    return super if current_user&.admin?

    @collection ||= super.where(
      id: Decidim::Assemblies::AssembliesWithUserRole.for(current_user).select(:id)
    )
  end
end

Rails.application.config.to_prepare do
  Decidim::Assemblies::Permissions.prepend(StateAdminComponentPermissions)
  Decidim::Admin::Permissions.prepend(StateAdminGlobalPermissions)
  Decidim::Assemblies::Admin::AssembliesController.prepend(StateAdminAssembliesScope)
end

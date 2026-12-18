# frozen_string_literal: true

# Restrict state admins (Assembly Admin) from creating, deleting, or managing
# trash on components so each state only sees the modules enabled by the
# Organization Admin.
module StateAdminComponentPermissions
  RESTRICTED_COMPONENT_ACTIONS = [:create, :destroy, :soft_delete, :manage_trash, :restore].freeze

  def assembly_admin_action?
    return false if user.admin?
    return false unless can_manage_assembly?(role: :admin)

    if permission_action.subject == :component &&
       RESTRICTED_COMPONENT_ACTIONS.include?(permission_action.action)
      return disallow!
    end

    super
  end
end

Rails.application.config.to_prepare do
  Decidim::Assemblies::Permissions.prepend(StateAdminComponentPermissions)
end

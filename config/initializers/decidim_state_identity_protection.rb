# frozen_string_literal: true

# Prevent state admins (Assembly Admin) from modifying a state's title or URL
# slug. Only Organization Admins (user.admin?) can change those fields.
module StateIdentityProtection
  module ControllerPatch
    private

    def assembly_params
      raw = super
      return raw if current_user&.admin? || current_assembly.blank?

      sanitized = raw.reject do |key, _|
        key_str = key.to_s
        key_str == "slug" || key_str == "title" || key_str.start_with?("title_")
      end
      sanitized.merge("slug" => current_assembly.slug, "title" => current_assembly.title)
    end
  end

  module UpdateAssemblyPatch
    protected

    def attributes
      attrs = super
      return attrs if current_user&.admin?

      attrs.except(:title, :slug)
    end
  end
end

Rails.application.config.to_prepare do
  Decidim::Assemblies::Admin::AssembliesController.prepend(StateIdentityProtection::ControllerPatch)
  Decidim::Assemblies::Admin::UpdateAssembly.prepend(StateIdentityProtection::UpdateAssemblyPatch)
end

# frozen_string_literal: true

# Hide Participatory Processes from public and admin navigation using Decidim's Menu API.
Rails.application.config.after_initialize do
  [:menu, :mobile_menu, :home_content_block_menu, :admin_menu_modules].each do |menu_name|
    Decidim.menu menu_name do |menu|
      menu.remove_item :participatory_processes
    end
  end
end

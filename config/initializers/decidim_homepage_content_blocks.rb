# frozen_string_literal: true

# Remove unused Decidim homepage content blocks and register official COPARMEX
# informational blocks so both the public homepage and Admin landing-page editor
# reflect the state-voting portal architecture.
Rails.application.config.after_initialize do
  removed_homepage_blocks = [
    :highlighted_processes,
    :upcoming_meetings,
    :how_to_participate
  ]

  homepage_blocks = Decidim.content_blocks.for(:homepage)
  homepage_blocks.delete_if do |manifest|
    removed_homepage_blocks.include?(manifest.name.to_sym)
  end

  [
    {
      name: :coparmex_voting_process,
      cell: "coparmex/content_blocks/voting_process",
      public_name_key: "decidim.content_blocks.coparmex_voting_process.name"
    },
    {
      name: :coparmex_institutional_trust,
      cell: "coparmex/content_blocks/institutional_trust",
      public_name_key: "decidim.content_blocks.coparmex_institutional_trust.name"
    },
    {
      name: :coparmex_help_faq,
      cell: "coparmex/content_blocks/help_faq",
      public_name_key: "decidim.content_blocks.coparmex_help_faq.name"
    }
  ].each do |definition|
    next if homepage_blocks.any? { |manifest| manifest.name.to_sym == definition[:name] }

    Decidim.content_blocks.register(:homepage, definition[:name]) do |content_block|
      content_block.cell = definition[:cell]
      content_block.public_name_key = definition[:public_name_key]
    end
  end
end

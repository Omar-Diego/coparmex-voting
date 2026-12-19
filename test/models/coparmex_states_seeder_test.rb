# frozen_string_literal: true

require "test_helper"

class CoparmexStatesSeederTest < ActiveSupport::TestCase
  setup do
    @organization = Decidim::Organization.create!(
      name: { "es" => "Portal de Votaciones COPARMEX", "en" => "COPARMEX Voting Portal", "fr" => "Fake Org" },
      description: { "es" => "<p>Oficial</p>", "en" => "<p>Official</p>", "fr" => "<p>Placeat nam</p>" },
      host: "states-#{SecureRandom.hex(4)}.lvh.me",
      default_locale: "es",
      available_locales: %w(es en),
      reference_prefix: "CS",
      tos_version: Time.current
    )

    @qro = Decidim::Assembly.create!(
      organization: @organization,
      title: { "es" => "Querétaro", "en" => "Queretaro" },
      subtitle: { "es" => "Old", "en" => "Old" },
      short_description: { "es" => "<p>Old</p>", "en" => "<p>Old</p>" },
      description: { "es" => "<p>Old</p>", "en" => "<p>Old</p>" },
      slug: "qro",
      published_at: Time.current
    )
    @qro_elections = Decidim::Component.create!(
      participatory_space: @qro,
      manifest_name: :elections,
      name: { "es" => "Elecciones", "en" => "Elections" },
      published_at: Time.current
    )
    @qro_election = Decidim::Elections::Election.create!(
      component: @qro_elections,
      title: { "es" => "VOTACION PRESIDENTE", "en" => "PRESIDENT VOTE" },
      description: { "es" => "<p>Real election</p>", "en" => "<p>Real election</p>" },
      census_manifest: "internal_users"
    )

    @fake_parent = Decidim::Assembly.create!(
      organization: @organization,
      title: { "es" => "Quas officiis odit.", "en" => "Quas officiis." },
      subtitle: { "es" => "Delectus et.", "en" => "Delectus et." },
      short_description: { "es" => "<p>Placeat nam.</p>", "en" => "<p>Placeat nam.</p>" },
      description: { "es" => "<p>Nam occaecati.</p>", "en" => "<p>Nam occaecati.</p>" },
      slug: "linger-book",
      published_at: Time.current
    )
    @fake_child = Decidim::Assembly.create!(
      organization: @organization,
      parent: @fake_parent,
      title: { "es" => "Voluptates eius.", "en" => "Voluptates." },
      subtitle: { "es" => "Molestiae et.", "en" => "Molestiae et." },
      short_description: { "es" => "<p>Corporis nulla.</p>", "en" => "<p>Corporis nulla.</p>" },
      description: { "es" => "<p>Ut error.</p>", "en" => "<p>Ut error.</p>" },
      slug: "academy-trivial",
      published_at: Time.current
    )
    @fake_process = Decidim::ParticipatoryProcess.create!(
      organization: @organization,
      title: { "es" => "Recusandae fugiat.", "en" => "Recusandae." },
      subtitle: { "es" => "Nam occaecati.", "en" => "Nam occaecati." },
      short_description: { "es" => "<p>Placeat nam.</p>", "en" => "<p>Placeat nam.</p>" },
      description: { "es" => "<p>Placeat nam.</p>", "en" => "<p>Placeat nam.</p>" },
      slug: "freckle-perception",
      published_at: Time.current
    )
    @fake_user = Decidim::User.create!(
      organization: @organization,
      email: "vote-author-assembly-1-abc@example.org",
      name: "Faker Voter",
      nickname: "faker_voter_#{SecureRandom.hex(3)}",
      password: "decidim123456789",
      password_confirmation: "decidim123456789",
      confirmed_at: Time.current,
      tos_agreement: true,
      accepted_tos_version: @organization.tos_version
    )
    @fake_help = Decidim::ContextualHelpSection.create!(
      organization: @organization,
      section_id: "assemblies",
      content: { "es" => "<p>Iure dolores molestiae unde placeat minima.</p>", "en" => "<p>Placeat nam.</p>" }
    )
  end

  test "catalog lists all 32 Mexican states with existing stock image assets" do
    catalog = Coparmex::StatesSeeder.catalog

    assert_equal 32, catalog.size
    assert_equal 32, catalog.map { |s| s["slug"] }.uniq.size
    catalog.each do |entry|
      path = Coparmex::StatesSeeder::ASSETS_DIR.join(entry["image"])
      assert File.exist?(path), "Missing stock image for #{entry["slug"]}: #{path}"
      assert entry.dig("title", "es").present?
      assert entry.dig("subtitle", "es").present?
      assert entry.dig("description", "es").present?
    end
  end

  test "seeder removes fake seed spaces, preserves Qro elections, and seeds all 32 states idempotently" do
    Coparmex::StatesSeeder.call(@organization, clean_fake: true)

    assert_equal 32, Decidim::Assembly.where(organization: @organization).count
    assert_equal 0, Decidim::ParticipatoryProcess.where(organization: @organization).count
    assert_nil Decidim::Assembly.find_by(id: @fake_parent.id)
    assert_nil Decidim::Assembly.find_by(id: @fake_child.id)
    assert_nil Decidim::ParticipatoryProcess.find_by(id: @fake_process.id)
    assert_nil Decidim::User.find_by(id: @fake_user.id)

    @organization.reload
    assert_equal %w(en es), @organization.name.keys.sort
    assert_equal "COPARMEX", @organization.short_name["es"]
    assert_not_includes @fake_help.reload.content["es"], "placeat"

    @qro.reload
    assert_equal "qro", @qro.slug
    assert_equal Date.new(1978, 12, 4), @qro.creation_date
    assert_includes @qro.description["es"], "coparmexqro.org"
    assert_includes @qro.description["es"], "248 2150"
    assert_includes @qro.local_area["es"], "Fray Luis de León"
    assert @qro.hero_image.attached?
    assert Decidim::Elections::Election.exists?(@qro_election.id)

    cdmx = Decidim::Assembly.find_by!(organization: @organization, slug: "ciudad-de-mexico")
    assert_equal "Ciudad de México", cdmx.title["es"]
    assert cdmx.hero_image.attached?
    assert cdmx.promoted?
    assert cdmx.components.exists?(manifest_name: "elections")
    assert_equal Coparmex::StatesSeeder::FEATURED_SLUGS.size,
                 Decidim::Assembly.where(organization: @organization, promoted: true).count
    assert_not Decidim::Assembly.find_by!(organization: @organization, slug: "aguascalientes").promoted?
    assert Decidim::ContentBlock.exists?(
      organization: @organization,
      scope_name: :assembly_homepage,
      scoped_resource_id: cdmx.id,
      manifest_name: "hero"
    )

    # Second call must be idempotent.
    assert_no_difference -> { Decidim::Assembly.where(organization: @organization).count } do
      Coparmex::StatesSeeder.call(@organization, clean_fake: true)
    end
  end
end

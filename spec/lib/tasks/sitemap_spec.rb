require "rails_helper"

describe "Sitemap" do
  let(:sitemap_dir) { Rails.root.join("tmp", "sitemap_spec") }

  around do |example|
    default_public_path = SitemapGenerator::Sitemap.public_path.to_s
    SitemapGenerator::Sitemap.public_path = sitemap_dir.to_s

    example.run
  ensure
    SitemapGenerator::Sitemap.public_path = default_public_path
    FileUtils.rm_r(sitemap_dir, force: true)
  end

  it "lists a proposal only once it is accepted, its path carrying the title" do
    Setting["process.proposals"] = true
    accepted_proposal = create(:proposal, title: "Benches in the park")
    create(:proposal, title: "Benches by the river", admin_accepted: false)

    load Rails.root.join("config", "sitemap.rb")
    sitemap = File.read(sitemap_dir.join("sitemap.xml"))

    expect(sitemap).to include(Rails.application.routes.url_helpers.proposal_path(accepted_proposal))
    expect(sitemap).not_to include("benches-by-the-river")
  end
end

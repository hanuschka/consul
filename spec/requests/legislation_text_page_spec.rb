require "rails_helper"

# The text of a text participation on the project page. The first heading of the text stands
# right after the opening tag of the annotatable section, so a tag left open swallows it.
describe "The text of a text participation on the project page", type: :request do
  let(:projekt) { create(:projekt) }
  let(:phase) { projekt.projekt_phases.create!(type: "ProjektPhase::LegislationPhase", active: true) }
  let(:html) { Capybara.string(response.body) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  it "shows the first heading of the text as a heading and lists it in the contents" do
    phase.reload.legislation_process.draft_versions.create!(
      title: "Leitfaden",
      status: "published",
      body: "# Ziel des Leitfadens\n\nDie Stadt beteiligt ihre Bürger.\n\n## Geltungsbereich\n\nAlle Projekte."
    )

    get page_path(projekt.page.slug, projekt_phase_id: phase.id)

    expect(response).to have_http_status(:ok)
    expect(html).to have_css(".legislation-annotatable > h1#ziel-des-leitfadens", text: "Ziel des Leitfadens")
    expect(html).to have_css(".dt-text--toc-list a[href='#ziel-des-leitfadens']", text: "Ziel des Leitfadens")
  end
end

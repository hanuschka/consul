require "rails_helper"

# A phase keeps one block for the editors, its introduction at the top. The block between the
# head and the list of polls and the closing block below the phase stand only where a text
# was written into them before (Tobias, 05.12.2026: "3 leere inhaltsblöcke nicht nötig. einer
# oben reicht"). A phase holds one poll, so its bar shows no number and no switch of the view.
describe "The blocks of the editors in a phase", type: :request do
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:voting_phase, projekt: projekt, active: true) }
  let!(:poll) { create(:poll, projekt_phase: phase, name: "Termin für das Parkfest") }
  let(:document) { Nokogiri::HTML(response.body) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    Setting["extended_feature.polls.intro_text_for_polls"] = true
    login_as(create(:administrator).user)
  end

  def fill(key, body)
    SiteCustomization::ContentBlock.custom_block_for(key).update!(body: body)
  end

  def phase_area
    document.at_css("#footer-content") || document
  end

  def open_phase
    get page_path(projekt.page.slug, projekt_phase_id: phase.id)
    expect(response).to have_http_status(:ok)
  end

  it "offers the editors one empty block, above the head of the phase" do
    open_phase

    expect(phase_area.css(".content-block-empty-hint").size).to eq 1
    expect(phase_area.at_css("[id='projekt_footer_tab_explainer_#{phase.id}']")).to be_present
    expect(phase_area.at_css("[id='projekt_footer_tab_outro_#{phase.id}']")).to be_nil
    expect(phase_area.at_css("[id='polls_welcome']")).to be_nil
  end

  it "keeps a text written before into the block below the head and the closing block" do
    fill("polls_welcome", "<p>So läuft die Abstimmung.</p>")
    fill("projekt_footer_tab_outro_#{phase.id}", "<p>Danke fürs Mitmachen.</p>")

    open_phase

    expect(response.body).to include("So läuft die Abstimmung.")
    expect(response.body).to include("Danke fürs Mitmachen.")
  end

  it "shows the one poll without a number and without a switch of the view" do
    open_phase

    expect(response.body).to include("Termin für das Parkfest")
    expect(phase_area.at_css(".list-toolbar")).to be_nil
  end
end

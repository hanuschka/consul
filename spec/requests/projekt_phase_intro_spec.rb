require "rails_helper"

describe "The introduction of a phase on the projekt page", type: :request do
  let(:projekt) { create(:projekt) }
  let(:html) { Capybara.string(response.body) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    # Editors see the place of the introduction even while it is empty.
    login_as(create(:administrator).user)
  end

  def add_phase(type)
    projekt.projekt_phases.create!(type: "ProjektPhase::#{type}", active: true)
  end

  def intro_key(phase)
    "projekt_footer_tab_explainer_#{phase.id}"
  end

  # The head and the bar of the list are one card, the introduction follows it, above the map
  # and the list (Tobias, 06.12.2026).
  %w[ProposalPhase DebatePhase].each do |type|
    it "stands below the head and the bar of the list of a #{type}, above the map and the list" do
      phase = add_phase(type)

      get page_path(projekt.page.slug, projekt_phase_id: phase.id)

      expect(response).to have_http_status(:ok)
      expect(html).to have_css(
        "#footer-content .phase-head + .projekt-footer--inner > .list-head:first-child + .main-column"
      )
      expect(html).to have_no_css("#footer-content .main-column + .phase-head")
      expect(response.body.scan(intro_key(phase)).size).to eq 1
    end
  end

  # Views without a bar, among them those shared with the old design.
  %w[QuestionPhase EventPhase NewsfeedPhase LivestreamPhase LegislationPhase].each do |type|
    it "stands once right below the head of a #{type}" do
      phase = add_phase(type)

      get page_path(projekt.page.slug, projekt_phase_id: phase.id)

      expect(response).to have_http_status(:ok)
      expect(html).to have_css("#footer-content .phase-head + .main-column")
      expect(response.body.scan(intro_key(phase)).size).to eq 1
    end
  end

  it "leaves visitors no empty line where the block holds an empty paragraph only" do
    phase = add_phase("ProposalPhase")
    SiteCustomization::ContentBlock.custom_block_for(intro_key(phase)).update!(body: "<p></p>")
    login_as(create(:user))

    get page_path(projekt.page.slug, projekt_phase_id: phase.id)

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include intro_key(phase)
    expect(html).to have_css("#footer-content .projekt-footer--inner > .list-head:first-child")
    expect(html).to have_no_css("#footer-content .projekt-footer--inner > .main-column")
  end

  it "does so as well where the tab is loaded on its own" do
    phase = add_phase("QuestionPhase")

    get projekt_phase_footer_tab_page_path(projekt.page, phase), xhr: true

    expect(response).to have_http_status(:ok)
    expect(response.body.scan(intro_key(phase)).size).to eq 1
    expect(response.body.index(intro_key(phase))).to be > response.body.index("phase-head--row")
  end
end

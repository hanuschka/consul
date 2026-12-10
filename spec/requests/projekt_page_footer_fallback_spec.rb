require "rails_helper"

describe "Projekt page footer fallback", type: :request do
  let(:projekt) { create(:projekt) }
  let(:page) { projekt.page }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  it "shows the phase overview when the requested section is not public" do
    projekt_phase = create(:proposal_phase, projekt: projekt, active: true)
    create(:proposal, projekt_phase: projekt_phase, title: "Mehr Bänke am Flussufer")

    get page_path(page.slug, projekt_phase_id: projekt_phase.id, section: "evaluation")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Mehr Bänke am Flussufer")
  end

  it "shows the phase overview when poll statistics are requested on a phase without polls" do
    projekt_phase = create(:proposal_phase, projekt: projekt, active: true)
    create(:proposal, projekt_phase: projekt_phase, title: "Trinkbrunnen am Marktplatz")
    sign_in(create(:administrator).user)

    get page_path(page.slug, projekt_phase_id: projekt_phase.id, section: "poll_stats")

    expect(response.body).to include("Trinkbrunnen am Marktplatz")
  end

  it "falls back to the configured default tab when the requested phase is hidden" do
    first_phase = create(:proposal_phase, projekt: projekt, active: true)
    default_phase = create(:proposal_phase, projekt: projekt, active: true)
    hidden_phase = create(:proposal_phase, projekt: projekt, active: true, frontend_visibility: false)
    create(:proposal, projekt_phase: first_phase, title: "Beitrag der ersten Phase")
    create(:proposal, projekt_phase: default_phase, title: "Beitrag der Standardphase")
    ProjektSetting
      .find_or_initialize_by(projekt: projekt, key: "projekt_custom_feature.default_footer_tab")
      .update!(value: default_phase.id)

    get page_path(page.slug, projekt_phase_id: hidden_phase.id)

    expect(response.body).to include("Beitrag der Standardphase")
    expect(response.body).not_to include("Beitrag der ersten Phase")
  end
end

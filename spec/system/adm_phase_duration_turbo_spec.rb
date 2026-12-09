require "rails_helper"

describe "Changing a phase's dates in /adm", type: :system do
  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt, name: "Stadtpark") }
  let!(:phase) do
    create(:proposal_phase, projekt: projekt, start_date: Date.new(2026, 1, 1), end_date: Date.new(2026, 1, 31))
  end

  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before { login_as(admin) }

  def turbo_marker
    page.evaluate_script("window.turboMarker")
  end

  it "navigates by Turbo from the projekt to the phase and saves the dates in place" do
    visit details_adm_projekts_projekt_path(projekt)
    expect(page).to have_css("h1.adm-page-title", text: "Stadtpark")
    page.execute_script("window.turboMarker = 'kept'")

    within("nav.adm-tabs") { click_link I18n.t("adm.projekts.projekts.tabs.phases") }
    expect(page).to have_css("nav.adm-tabs a.adm-tab.active", text: I18n.t("adm.projekts.projekts.tabs.phases"))

    within(find("tr", text: phase.title)) do
      find(".kern-table__actions-toggle").click
      find(".kern-table__actions-menu a", text: I18n.t("adm.projekts.phases.projekt_phase.duration")).click
    end
    expect(page).to have_css("h1.adm-page-title", text: phase.title)
    expect(page).to have_current_path(duration_adm_projekts_phase_path(phase))
    expect(turbo_marker).to eq "kept"

    within("turbo-frame#duration__dates") do
      fill_in "projekt_phase_proposal_phase_start_date", with: Date.new(2026, 3, 1)
      fill_in "projekt_phase_proposal_phase_end_date", with: Date.new(2026, 3, 31)
      page.execute_script("document.querySelector('#duration__dates form').dataset.marker = 'old'")
      find("button[type=submit]", text: I18n.t("shared.submit")).click
    end

    expect(page).to have_no_css("#duration__dates form[data-marker]")
    expect(page).to have_current_path(duration_adm_projekts_phase_path(phase))
    expect(turbo_marker).to eq "kept"
    expect(phase.reload.start_date).to eq Date.new(2026, 3, 1)
    expect(phase.end_date).to eq Date.new(2026, 3, 31)
  end
end

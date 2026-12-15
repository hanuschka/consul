require "rails_helper"

# The "Nutzeransicht" of the admin bar shows a project page as a citizen sees it, also after a
# phase was opened in place (Tobias, 05.12.2026).
describe "The user view of a project page", type: :system do
  let(:projekt) { create(:projekt) }
  let!(:comment_phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::CommentPhase", active: true, phase_tab_name: "Talk")
  end
  let!(:proposal_phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::ProposalPhase", active: true, phase_tab_name: "Ideas",
                                   start_date: 2.days.ago, end_date: 10.days.from_now)
  end
  let!(:internal_phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::QuestionPhase", active: true, frontend_visibility: false,
                                   phase_tab_name: "Internal")
  end

  before { login_as(create(:administrator).user) }

  def displayed?(selector)
    page.evaluate_script(<<~JS)
      (function() {
        var element = document.querySelector(#{selector.to_json});
        return !!element && getComputedStyle(element).display !== "none" && element.getClientRects().length > 0;
      })()
    JS
  end

  def panel_entry(phase)
    ".phase-tabs--panel li:has(> [data-projekt-phase-id='#{phase.id}'])"
  end

  it "leaves out the phases visitors do not see and brings them back in the admin view" do
    visit page_path(projekt.page.slug)

    expect(page).to have_css("#filter-subnav-#{internal_phase.id}", visible: :visible)

    find(".js-user-view-button").click

    expect(page).to have_css("body.-preview-mode")
    expect(page).to have_no_css("#filter-subnav-#{internal_phase.id}", visible: :visible)
    expect(page).to have_css("#filter-subnav-#{proposal_phase.id}", visible: :visible)
    expect(page).to have_css(panel_entry(internal_phase), visible: :all, class: "-hidden-from-visitors")
    expect(page).to have_css(panel_entry(proposal_phase), visible: :all)
    expect(page).to have_no_css(panel_entry(proposal_phase), visible: :all, class: "-hidden-from-visitors")

    find(".js-admin-view-button").click

    expect(page).to have_css("#filter-subnav-#{internal_phase.id}", visible: :visible)
  end

  it "shows the head of the project as visitors get it: no empty subtitle, the title without the pencil room" do
    projekt.page.update!(subtitle: "")

    visit page_path(projekt.page.slug)

    expect(displayed?(".custom-page--banner-description")).to be true

    find(".js-user-view-button").click

    expect(page).to have_css("body.-preview-mode")
    expect(displayed?(".custom-page--banner-description")).to be false
    padding = page.evaluate_script(<<~JS)
      getComputedStyle(document.querySelector(".custom-page--banner .projekt-banner-edit-field-container")).padding
    JS
    expect(padding).to eq "0px"

    find(".js-admin-view-button").click

    expect(page).to have_no_css("body.-preview-mode")
    expect(displayed?(".custom-page--banner-description")).to be true
  end

  it "keeps the user view for a phase opened in place" do
    sidebar_card = "#proposals-sidebar .js-sidebar-card:has(.js-content-block)"

    visit page_path(projekt.page.slug, projekt_phase_id: proposal_phase.id)

    expect(page).to have_css(sidebar_card, visible: :visible)

    visit page_path(projekt.page.slug, projekt_phase_id: comment_phase.id)
    find(".js-user-view-button").click
    find("#phase-link-#{proposal_phase.id}").click

    expect(page).to have_css("#filter-subnav-#{proposal_phase.id} a[aria-current=page]")
    expect(page).to have_css("#proposals-sidebar", visible: :all)
    expect(page).to have_no_css(sidebar_card, visible: :visible)
    expect(displayed?(sidebar_card)).to be false

    find(".js-admin-view-button").click

    expect(page).to have_css(sidebar_card, visible: :visible)
  end

  describe "a project whose visitors see one phase only" do
    let(:single) { create(:projekt) }
    let!(:open_phase) do
      single.projekt_phases.create!(type: "ProjektPhase::CommentPhase", active: true, phase_tab_name: "Talk")
    end
    let!(:staff_phase) do
      single.projekt_phases.create!(type: "ProjektPhase::QuestionPhase", active: true, frontend_visibility: false,
                                    phase_tab_name: "Internal")
    end

    it "shows the page as visitors get it: no bar of tabs, the name in the head" do
      visit page_path(single.page.slug, projekt_phase_id: open_phase.id)

      expect(page).to have_css(".js-phase-tabs", visible: :visible)
      expect(page).to have_no_css("#footer-content .phase-head-title", visible: :visible)

      find(".js-user-view-button").click

      expect(page).to have_no_css(".js-phase-tabs", visible: :visible)
      within("#footer-content .phase-head") do
        expect(page).to have_css("h2.phase-head-title--heading", text: "Talk", visible: :visible)
      end
      expect(page).to have_css("[id='phase-link-#{open_phase.id}']", count: 1, visible: :all)

      find(".js-admin-view-button").click

      expect(page).to have_css(".js-phase-tabs", visible: :visible)
      expect(page).to have_no_css("#footer-content .phase-head-title", visible: :visible)
    end
  end
end

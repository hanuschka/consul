require "rails_helper"

describe "The menu of a phase in the phase bar", type: :system do
  let(:projekt) { create(:projekt) }
  let!(:comment_phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::CommentPhase", active: true, phase_tab_name: "Talk",
                                   given_order: 1)
  end
  let!(:proposal_phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::ProposalPhase", active: true, phase_tab_name: "Ideas",
                                   given_order: 2)
  end
  let!(:question_phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::QuestionPhase", active: true, phase_tab_name: "Poll",
                                   given_order: 3)
  end

  def menu_button(phase)
    find("#phase-menu-button-#{phase.id}")
  end

  def open_menu(phase)
    menu_button(phase).click

    expect(page).to have_css("#phase-menu-#{phase.id}", visible: :visible)
  end

  def tab_order
    page.evaluate_script(
      "Array.from(document.querySelectorAll('#filter-subnav .js-projekt-phase-tab'))" \
      ".map(function(tab) { return Number(tab.dataset.projektPhaseId) })"
    )
  end

  def focused_id
    page.evaluate_script("document.activeElement.id")
  end

  def wait_for_requests
    Timeout.timeout(Capybara.default_max_wait_time) do
      sleep 0.05 until page.evaluate_script("jQuery.active").zero?
    end
  end

  it "shows a citizen neither the button nor the menu" do
    visit page_path(projekt.page.slug)

    expect(page).to have_css("#filter-subnav-#{comment_phase.id}")
    expect(page).to have_no_css(".js-phase-menu-button", visible: :all)
    expect(page).to have_no_css(".js-phase-menu", visible: :all)
  end

  context "as a manager of the project" do
    before { login_as(create(:administrator).user) }

    it "keeps the bar in one line: one button per tab, the controls behind it" do
      visit page_path(projekt.page.slug)

      expect(page).to have_css(".phase-tab .js-phase-menu-button", count: 3)
      expect(page).to have_css(".js-phase-menu", count: 3, visible: :hidden)
      expect(page).to have_no_css(".projekt-phase--actions", visible: :all)

      tab_height = page.evaluate_script(
        "document.getElementById('filter-subnav-#{comment_phase.id}').offsetHeight"
      )
      link_height = page.evaluate_script(
        "document.querySelector('#filter-subnav-#{comment_phase.id} .projekt-footer-phase-link').offsetHeight"
      )

      expect(tab_height).to eq link_height
    end

    it "opens the menu of a phase, walks it with the keys and closes it with Escape" do
      visit page_path(projekt.page.slug)

      button = menu_button(question_phase)

      expect(button["aria-label"]).to eq "Manage phase “Poll”"
      expect(button["aria-expanded"]).to eq "false"

      open_menu(question_phase)

      expect(button["aria-expanded"]).to eq "true"

      within("#phase-menu-#{question_phase.id}") do
        expect(page).to have_css("[role=menuitem]", text: "Hide phase")
        expect(page).to have_css("[role=menuitem]", text: "Set as default phase")
        expect(page).to have_css("[role=menuitem]", text: "Send notification")
        expect(page).to have_css("a[role=menuitem][target=_blank]", text: "Edit phase")
        expect(page).to have_css("[role=menuitem]", text: "Move left")
        expect(page).to have_css("[role=menuitem][aria-disabled=true]", text: "Move right")
        expect(page).to have_css("[role=menuitem]", text: "Delete phase")
      end
      expect(page.evaluate_script("document.activeElement.textContent.trim()")).to eq "Hide phase"

      page.send_keys(:down)

      expect(page.evaluate_script("document.activeElement.textContent.trim()")).to eq "Set as default phase"

      page.send_keys(:escape)

      expect(page).to have_no_css("#phase-menu-#{question_phase.id}", visible: :visible)
      expect(button["aria-expanded"]).to eq "false"
      expect(focused_id).to eq "phase-menu-button-#{question_phase.id}"
    end

    it "offers to notify only where a phase can notify" do
      visit page_path(projekt.page.slug)

      expect(page).to have_css("#phase-menu-#{question_phase.id} .js-send-notifications-for-projekt-phase",
                               visible: :all)
      expect(page).to have_no_css("#phase-menu-#{comment_phase.id} .js-send-notifications-for-projekt-phase",
                                  visible: :all)
    end

    it "opens one menu at a time and closes it on a click beside it" do
      visit page_path(projekt.page.slug)

      open_menu(comment_phase)
      open_menu(proposal_phase)

      expect(page).to have_no_css("#phase-menu-#{comment_phase.id}", visible: :visible)

      find(".phase-head").click

      expect(page).to have_no_css(".js-phase-menu", visible: :visible)
    end

    it "hides a phase and shows it again" do
      visit page_path(projekt.page.slug)

      open_menu(proposal_phase)
      within("#phase-menu-#{proposal_phase.id}") { click_button "Hide phase" }

      expect(page).to have_css("#filter-subnav-#{proposal_phase.id}.-deactivated")
      expect(page).to have_no_css(".js-phase-menu", visible: :visible)
      wait_for_requests
      expect(proposal_phase.reload).not_to be_active

      open_menu(proposal_phase)
      within("#phase-menu-#{proposal_phase.id}") { click_button "Show phase" }

      expect(page).to have_no_css("#filter-subnav-#{proposal_phase.id}.-deactivated")
      wait_for_requests
      expect(proposal_phase.reload).to be_active
    end

    it "moves a phase one place and keeps the order" do
      visit page_path(projekt.page.slug)

      expect(tab_order).to eq [comment_phase.id, proposal_phase.id, question_phase.id]

      open_menu(comment_phase)

      within("#phase-menu-#{comment_phase.id}") do
        expect(page).to have_css("[role=menuitem][aria-disabled=true]", text: "Move left")

        click_button "Move right"
      end

      expect(tab_order).to eq [proposal_phase.id, comment_phase.id, question_phase.id]
      # The menu stays open, so the phase moves on.
      expect(page).to have_css("#phase-menu-#{comment_phase.id}", visible: :visible)

      within("#phase-menu-#{comment_phase.id}") { click_button "Move right" }

      expect(tab_order).to eq [proposal_phase.id, question_phase.id, comment_phase.id]
      expect(page).to have_css("#phase-menu-#{comment_phase.id} [aria-disabled=true]", text: "Move right")
      wait_for_requests
      expect(projekt.projekt_phases.reload.map(&:id)).to eq [proposal_phase.id, question_phase.id, comment_phase.id]

      visit page_path(projekt.page.slug)

      expect(tab_order).to eq [proposal_phase.id, question_phase.id, comment_phase.id]
    end

    def drag_tab(phase, onto:)
      source = find("#filter-subnav-#{phase.id}").native
      target = find("#filter-subnav-#{onto.id}").native

      # Step by step like a hand: the list makes room one place per movement.
      action = page.driver.browser.action.click_and_hold(source).move_by(12, 0).move_by(12, 0)
      [-30, -15, 0, 15, 30].each { |offset| action = action.move_to(target, offset, 0) }
      action.release.perform
    end

    # Tobias, 05.12.2026: "ziehen bitte". The entries of the menu stay for the keyboard.
    it "moves a phase by dragging its tab and keeps the order" do
      visit page_path(projekt.page.slug)

      expect(tab_order).to eq [comment_phase.id, proposal_phase.id, question_phase.id]

      drag_tab(comment_phase, onto: question_phase)

      expect(tab_order).to eq [proposal_phase.id, question_phase.id, comment_phase.id]
      expect(page).to have_no_css("#footer-content.show-loader")
      wait_for_requests
      expect(projekt.projekt_phases.reload.map(&:id)).to eq [proposal_phase.id, question_phase.id, comment_phase.id]

      visit page_path(projekt.page.slug)

      expect(tab_order).to eq [proposal_phase.id, question_phase.id, comment_phase.id]
    end

    it "moves no tab in the user view of the studio" do
      visit page_path(projekt.page.slug)
      find(".js-user-view-button").click

      expect(page).to have_css("body.-preview-mode")

      drag_tab(comment_phase, onto: question_phase)

      expect(tab_order).to eq [comment_phase.id, proposal_phase.id, question_phase.id]
    end

    it "deletes an empty phase after asking" do
      visit page_path(projekt.page.slug)

      open_menu(comment_phase)

      accept_confirm do
        within("#phase-menu-#{comment_phase.id}") { click_button "Delete phase" }
      end

      expect(page).to have_no_css("#filter-subnav-#{comment_phase.id}")
      expect(page).to have_no_css("#phase-menu-#{comment_phase.id}", visible: :all)
      wait_for_requests
      expect(ProjektPhase.exists?(comment_phase.id)).to be false
    end

    it "leaves a phase with contributions where it is and says why" do
      create(:proposal, projekt_phase: proposal_phase)

      visit page_path(projekt.page.slug)

      open_menu(proposal_phase)

      within("#phase-menu-#{proposal_phase.id}") do
        expect(page).to have_css(".js-delete-projekt-phase[aria-disabled=true] .phase-menu--note")

        find(".js-delete-projekt-phase").click
      end

      expect(page).to have_css("#filter-subnav-#{proposal_phase.id}")
      expect(ProjektPhase.exists?(proposal_phase.id)).to be true
    end

    it "shows the user view of the studio without button and menu" do
      visit page_path(projekt.page.slug)

      open_menu(comment_phase)
      find(".js-user-view-button").click

      expect(page).to have_css("body.-preview-mode")
      expect(page).to have_no_css(".js-phase-menu-button", visible: :visible)
      expect(page).to have_no_css(".js-phase-menu", visible: :visible)

      find(".js-admin-view-button").click

      expect(page).to have_css(".js-phase-menu-button", count: 3, visible: :visible)
      expect(page).to have_no_css(".js-phase-menu", visible: :visible)
    end
  end
end

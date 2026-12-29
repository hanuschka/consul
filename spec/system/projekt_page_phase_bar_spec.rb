require "rails_helper"

describe "The phase bar of a projekt page", type: :system do
  let(:projekt) { create(:projekt) }
  let!(:comment_phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::CommentPhase", active: true, phase_tab_name: "Talk")
  end
  let!(:proposal_phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::ProposalPhase", active: true, phase_tab_name: "Ideas",
                                   start_date: 2.days.ago, end_date: 10.days.from_now)
  end
  let!(:proposal) { create(:proposal, projekt_phase: proposal_phase, title: "More trees on the square") }

  def add_phases(count)
    types = %w[QuestionPhase EventPhase MilestonePhase NewsfeedPhase LivestreamPhase ArgumentPhase]

    count.times do |index|
      projekt.projekt_phases.create!(type: "ProjektPhase::#{types[index % types.size]}", active: true,
                                     phase_tab_name: "A rather long name of a phase #{index}")
    end
  end

  def tab_ids
    page.evaluate_script(
      "Array.from(document.querySelectorAll('#filter-subnav .js-phase-tab-link')).map(function(tab) { return tab.id })"
    )
  end

  def focused_id
    page.evaluate_script("document.activeElement.id")
  end

  it "is a navigation of links that marks the open phase as the current page" do
    visit page_path(projekt.page.slug)

    expect(page).to have_css("nav.js-phase-tabs[aria-label] ul#filter-subnav")
    expect(page).to have_css("#filter-subnav-#{comment_phase.id} a[aria-current=page]")
    expect(page).to have_no_css("#filter-subnav-#{proposal_phase.id} a[aria-current]")
    expect(page).to have_no_css(".js-phase-tabs [role=tablist], .js-phase-tabs [role=tab], .js-phase-tabs [aria-selected]")
    expect(page).to have_no_css("#footer-content[role]")

    find("#filter-subnav-#{proposal_phase.id} a.projekt-footer-phase-link").click

    expect(page).to have_css("#filter-subnav-#{proposal_phase.id} a[aria-current=page]")
    expect(page).to have_no_css("#filter-subnav-#{comment_phase.id} a[aria-current]")
    expect(page).to have_css("#filter-subnav a[aria-current]", count: 1)
  end

  it "keeps the menu buttons of the admin beside the links, which a list of tabs would not allow" do
    login_as(create(:administrator).user)
    visit page_path(projekt.page.slug)

    expect(page).to have_css("#filter-subnav-#{comment_phase.id} .js-phase-menu-button[aria-label]")
    expect(page).to have_no_css(".js-phase-tabs [role=tablist], .js-phase-tabs [role=tab]")
  end

  it "names the phase on the tab and tells time and who may take part in the head of the phase" do
    visit page_path(projekt.page.slug, projekt_phase_id: proposal_phase.id)

    within("#filter-subnav-#{proposal_phase.id}") do
      expect(page).to have_css(".phase-tab--name", text: "Ideas")
      expect(page).to have_css(".phase-tab--count", text: "1")
      expect(page).to have_no_css(".time-icon")
    end

    within("#footer-content .phase-head") do
      expect(page).to have_css("h2", text: "Ideas")
      # The time stands in the time line of the head (form B, decided 05.12.2026).
      expect(page).to have_css(".phase-head--timeline .phase-head--line")
      expect(page).to have_css(".phase-head--left")
      expect(page).to have_css(".phase-head--meta .geo-restriction-icon")
      expect(page).to have_no_css(".phase-head--action")
    end
    # The button stands in the bar of the list (decided 04.12.2026, galerie/phasenseite).
    expect(page).to have_css("#footer-content .list-toolbar--action a.new-resource-button")
    expect(page).to have_css("#footer-content a.new-resource-button", count: 1)
  end

  it "gives the head of the phase that opens" do
    visit page_path(projekt.page.slug)

    expect(page).to have_css("#footer-content .phase-head h2", text: "Talk")
    expect(page).to have_no_css("#footer-content .phase-head--action")

    find("#filter-subnav-#{proposal_phase.id} a.projekt-footer-phase-link").click

    expect(page).to have_css("#footer-content .phase-head h2", text: "Ideas")
    expect(page).to have_css("#footer-content .list-toolbar--action a.new-resource-button")
    expect(page).to have_css("#footer-content .phase-head", count: 1)
  end

  it "keeps the sections of a phase in its head and opens them from there" do
    visit page_path(projekt.page.slug, projekt_phase_id: proposal_phase.id)

    expect(page).to have_css("#footer-content .phase-head h2", text: "Ideas")
    expect(page).to have_no_css("#footer-content .projekt-phase-subnav")

    login_as(create(:administrator).user)
    visit page_path(projekt.page.slug, projekt_phase_id: proposal_phase.id)

    expect(page).to have_css("#footer-content .phase-head--subnav custom-tab[for='overview']")
    expect(page).to have_css("#footer-content .projekt-phase-subnav", count: 1)

    find("#footer-content .phase-head--subnav custom-tab[for='evaluation']").click

    expect(page).to have_css("#footer-content .phase-head--subnav custom-tab[for='evaluation'].-active")
    expect(page).to have_css("#footer-content .phase-head h2", text: "Ideas")
    expect(page).to have_css("#footer-content .phase-head", count: 1)
    expect(page).to have_no_css("#footer-content .list-toolbar")
  end

  def joint
    page.evaluate_script(<<~JS)
      (function() {
        var head = document.querySelector("#footer-content .phase-head");
        var bar = document.querySelector("#footer-content .list-toolbar");
        var gap = bar ? Math.round(bar.getBoundingClientRect().top - head.getBoundingClientRect().bottom) : null;

        return [window.getComputedStyle(head).marginBottom, gap, bar && window.getComputedStyle(bar).borderTopLeftRadius];
      })()
    JS
  end

  it "hangs the bar of the list on the head of the phase: one card, until the bar stays in view" do
    visit page_path(projekt.page.slug, projekt_phase_id: proposal_phase.id)

    expect(page).to have_css("#footer-content .phase-head + .projekt-footer--inner > .list-head:first-child")
    expect(joint).to eq ["0px", 0, "0px"]
    expect(page).to have_no_css(".js-list-head.-stuck")

    page.execute_script("document.body.style.paddingBottom = '3000px'; window.scrollTo(0, document.body.scrollHeight);")

    expect(page).to have_css(".js-list-head.-stuck")
    expect(joint.last).to eq "14px"

    page.execute_script("window.scrollTo(0, 0);")

    expect(page).to have_no_css(".js-list-head.-stuck")
    expect(joint.last).to eq "0px"
  end

  it "leaves the head of a phase without a list a band of its own" do
    visit page_path(projekt.page.slug, projekt_phase_id: comment_phase.id)

    expect(page).to have_css("#footer-content .phase-head")
    expect(joint).to eq ["20px", nil, nil]
  end

  it "moves between the links with the arrow keys and opens a phase with the space bar" do
    visit page_path(projekt.page.slug)
    ids = tab_ids

    find("##{ids.first}").send_keys(:right)
    expect(focused_id).to eq ids.second

    find("##{ids.second}").send_keys(:left)
    expect(focused_id).to eq ids.first

    find("##{ids.first}").send_keys(:end)
    expect(focused_id).to eq ids.last

    find("##{ids.last}").send_keys(:home)
    expect(focused_id).to eq ids.first

    find("#phase-link-#{proposal_phase.id}").send_keys(:space)
    expect(page).to have_css("li#filter-subnav-#{proposal_phase.id}.is-active")
    expect(page).to have_css("#phase-link-#{proposal_phase.id}[aria-current=page]")
    # Every link stays reachable with the Tab key.
    expect(page).to have_no_css("#filter-subnav .js-phase-tab-link[tabindex]")
  end

  context "with more phases than fit in the line" do
    before { add_phases(8) }

    it "keeps them in one line and offers arrows and the list of all phases" do
      visit page_path(projekt.page.slug)

      tops = page.evaluate_script(
        "Array.from(document.querySelectorAll('#filter-subnav > li'))" \
        ".map(function(tab) { return Math.round(tab.getBoundingClientRect().top) })"
      )
      expect(tops.size).to eq 10
      expect(tops.uniq.size).to eq 1
      expect(page.evaluate_script("document.querySelector('.js-phase-tabs').offsetHeight")).to be <= 60

      expect(page).to have_css(".js-phase-tabs-arrow[data-direction='1']")
      expect(page).to have_no_css(".js-phase-tabs-arrow[data-direction='-1']")

      find(".js-phase-tabs-arrow[data-direction='1']").click
      expect(page).to have_css(".js-phase-tabs-arrow[data-direction='-1']")
    end

    it "opens a phase from the list of all phases" do
      visit page_path(projekt.page.slug)

      button = find(".js-phase-tabs-all-button", text: "10")
      expect(button["aria-expanded"]).to eq "false"
      expect(page).to have_no_css(".js-phase-tabs-panel")

      button.click
      expect(button["aria-expanded"]).to eq "true"

      within(".js-phase-tabs-panel") do
        expect(page).to have_css("a[aria-current='page']", text: "Talk")
        find("a", text: "Ideas").click
      end

      expect(page).to have_css("li#filter-subnav-#{proposal_phase.id}.is-active")
      expect(page).to have_css("#footer-content", text: "More trees on the square")
      expect(page).to have_no_css(".js-phase-tabs-panel")
      expect(page).to have_current_path(/projekt_phase_id=#{proposal_phase.id}/)

      find(".js-phase-tabs-all-button").click
      expect(page).to have_css(".js-phase-tabs-panel a[aria-current='page']", text: "Ideas")

      find(".js-phase-tabs-all-button").send_keys(:escape)
      expect(page).to have_no_css(".js-phase-tabs-panel")
    end
  end

  context "without more phases than fit in the line" do
    it "offers neither arrows nor the list of all phases" do
      visit page_path(projekt.page.slug)

      expect(page).to have_css("#filter-subnav .js-phase-tab-link", count: 2)
      expect(page).to have_no_css(".js-phase-tabs-arrow")
      expect(page).to have_no_css(".js-phase-tabs-all-button")
    end
  end

  context "on a phone" do
    before { page.driver.browser.manage.window.resize_to(390, 800) }
    after { page.driver.browser.manage.window.resize_to(1200, 800) }

    it "keeps the phases in one line that can be swiped" do
      add_phases(8)
      visit page_path(projekt.page.slug)

      tops = page.evaluate_script(
        "Array.from(document.querySelectorAll('#filter-subnav > li'))" \
        ".map(function(tab) { return Math.round(tab.getBoundingClientRect().top) })"
      )
      expect(tops.uniq.size).to eq 1
      expect(page.evaluate_script("document.querySelector('.js-phase-tabs').offsetHeight")).to be <= 60
      expect(page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")).to be true
      expect(page).to have_css(".js-phase-tabs-all-button")
    end

    it "leaves only the button in the fixed bar at the bottom" do
      visit page_path(projekt.page.slug, projekt_phase_id: proposal_phase.id)

      within(".mobile-fixed-on-bottom-action") do
        expect(page).to have_css("a.new-resource-button")
        expect(page).to have_no_css(".projekt-sidebar-cta--deadline")
      end
      expect(page).to have_no_css(".phase-head a.new-resource-button")
      expect(page).to have_css("#footer-content .phase-head--timeline .phase-head--line")
    end
  end
end

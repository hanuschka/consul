require "rails_helper"

describe "A project page with one phase only", type: :system do
  let(:phase) { create(:proposal_phase, active: true, phase_tab_name: "Ideas") }

  # The window is shared by all system specs: it gets its size back, as with :small_window.
  let!(:window_size) { Capybara.current_window.size }

  after { Capybara.current_window.resize_to(*window_size) }

  def panel_role
    page.evaluate_script("document.getElementById('footer-content').getAttribute('role')")
  end

  [1440, 390].each do |width|
    it "names the phase in its head instead of a phase bar at #{width} px" do
      page.current_window.resize_to(width, 900)

      visit page_path(phase.projekt.page.slug)

      expect(page).to have_no_css(".phase-tabs", visible: :all)
      within(".phase-head") do
        expect(page).to have_css("h2#phase-tab-#{phase.id}", text: "Ideas", visible: :visible)
      end
      # The phases form a navigation of links, so the content is no tab panel.
      expect(panel_role).to be_nil
    end
  end

  it "keeps the head with its name and the bar of the list as neighbours and one card" do
    page.current_window.resize_to(1440, 900)
    visit page_path(phase.projekt.page.slug)

    expect(page).to have_css(".phase-head:has(.phase-head-title) + .projekt-footer--inner " \
                             "> .list-head:first-child")
    head_bottom, bar_top, radius = page.evaluate_script(<<~JS)
      (function() {
        var head = document.querySelector(".phase-head:has(.phase-head-title)");
        var boxes = Array.from(head.nextElementSibling.querySelectorAll(".list-toolbar, .list-toolbar--main"))
          .map(function(bar) { return bar.getBoundingClientRect(); })
          .filter(function(box) { return box.height > 0; });
        return [head.getBoundingClientRect().bottom, boxes[0].top, getComputedStyle(head).borderBottomLeftRadius];
      })()
    JS
    expect(bar_top).to be_within(1).of(head_bottom)
    expect(radius).to eq "0px"
  end

  it "goes to the phase from its chip in the banner, without a bar of tabs to aim at" do
    page.current_window.resize_to(1440, 900)
    visit page_path(phase.projekt.page.slug)
    page.execute_script("window.__errors = []; window.addEventListener('error', function(e) { " \
                        "window.__errors.push(e.message); });")

    find(".js-banner-phase-chip", match: :first).click

    expect(page).to have_no_css("#footer-content.show-loader", wait: 5)
    sleep 1
    expect(page.evaluate_script("window.__errors")).to be_empty
    head = "document.querySelector('#footer-content .phase-head')"
    expect(page.evaluate_script("#{head}.getBoundingClientRect().top")).to be_between(0, 400)
  end

  it "keeps the phase bar, as wide as its tabs, as soon as there is a second phase" do
    create(:comment_phase, projekt: phase.projekt, active: true, phase_tab_name: "Talk")

    visit page_path(phase.projekt.page.slug)

    expect(page).to have_css(".phase-tabs .js-projekt-phase-tab", count: 2)
    expect(page).to have_no_css(".phase-head-title")
    bar, room = page.evaluate_script(<<~JS)
      (function() {
        var bar = document.querySelector(".phase-tabs");
        return [bar.offsetWidth, bar.parentElement.clientWidth];
      })()
    JS
    expect(bar).to be < room
  end

  context "as a manager of the project" do
    before { login_as(create(:administrator).user) }

    it "opens the menu of the phase from its head" do
      page.current_window.resize_to(1440, 900)

      visit page_path(phase.projekt.page.slug)

      within(".phase-head") { find("#phase-menu-button-#{phase.id}").click }

      expect(page).to have_css("#phase-menu-#{phase.id}", visible: :visible)
      expect(page).to have_css("#phase-menu-button-#{phase.id}[aria-expanded='true']")

      find("#phase-menu-#{phase.id} .js-phase-menu-item", match: :first).send_keys(:escape)

      expect(page).to have_css("#phase-menu-#{phase.id}", visible: :hidden)
    end
  end

  # Buttons in content blocks, the button of the sidebar and the links in mails and newsletters
  # all aim at #filter-subnav, which the bar of tabs carries when there is one.
  describe "the links that jump to the phase" do
    let(:phase) do
      create(:formular_phase, active: true, phase_tab_name: "Form",
                              start_date: 1.week.ago, end_date: 1.week.from_now)
    end

    it "find their target right before the phase" do
      page.current_window.resize_to(1440, 900)

      visit page_path(phase.projekt.page.slug)

      expect(page).to have_no_css(".phase-tabs", visible: :all)
      expect(page).to have_css("#filter-subnav", count: 1, visible: :all)
      expect(page).to have_css("#filter-subnav + #footer-content", visible: :all)
      expect(page).to have_css("#sidebar-cta a[href='#filter-subnav']", visible: :all)
    end

    it "take the visitor from the button of the sidebar to the phase" do
      page.current_window.resize_to(390, 900)

      visit page_path(phase.projekt.page.slug)
      find("#sidebar-cta a[href='#filter-subnav']").click

      head = "document.querySelector('#footer-content .phase-head')"
      expect(page.evaluate_script("#{head}.getBoundingClientRect().top")).to be_between(0, 400)
    end
  end
end

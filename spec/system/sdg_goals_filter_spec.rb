require "rails_helper"

# The card of the sustainable development goals narrows the overview of projects without a
# page load, together with the search term, and from the keyboard as well as by pointer.
describe "Goals of sustainable development narrow the overview of projects", type: :system do
  let!(:park) { create(:projekt, name: "Stadtpark Nord") }
  let!(:cycle_path) { create(:projekt, name: "Radweg Mitte") }

  # The page scripts read the CSRF meta tag, which is only rendered with forgery protection on.
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    Setting["feature.sdg"] = true
    Setting["sdg.process.projekts"] = true
    park.sdg_goals = [SDG::Goal[11], SDG::Goal[15]]
    park.sdg_targets = [SDG::Target["11.7"], SDG::Target["15.1"]]
    cycle_path.sdg_goals = [SDG::Goal[11]]
    cycle_path.sdg_targets = [SDG::Target["11.2"]]
  end

  # A mark on the window is gone after a page load.
  def mark_page
    expect(page).to have_css(".js-resources-list")
    page.execute_script("window.__samePage = true")
  end

  def same_page?
    page.evaluate_script("window.__samePage === true")
  end

  def chip(code)
    find("main .sidebar a[data-code='#{code}']")
  end

  it "narrows the list by a goal without a page load and says which goal is chosen" do
    visit projekts_path
    mark_page

    chip(15).click

    expect(page).to have_current_path(/sdg_goals=15/)
    expect(page).to have_no_css(".js-resources-list[aria-busy]")

    within(".js-resources-list") do
      expect(page).to have_content "Stadtpark Nord"
      expect(page).to have_no_content "Radweg Mitte"
    end

    expect(page).to have_css("main .sidebar a[data-code='15'][aria-current='true']")
    expect(page).to have_no_css("main .sidebar a[data-code='11'][aria-current]")
    expect(same_page?).to be true
  end

  it "works from the keyboard and returns to the chip" do
    visit projekts_path
    mark_page

    page.execute_script("document.querySelector(\"main .sidebar a[data-code='15']\").focus()")
    page.send_keys(:enter)

    expect(page).to have_current_path(/sdg_goals=15(&|$)/)
    expect(page).to have_css("main .sidebar a[data-code='15'][aria-current='true']")
    expect(page.evaluate_script("document.activeElement.getAttribute('data-code')")).to eq "15"
    expect(same_page?).to be true
  end

  it "keeps the search term" do
    visit projekts_path(search: "Stadtpark")
    mark_page

    chip(11).click

    expect(page).to have_current_path(/search=Stadtpark/)
    expect(page).to have_current_path(/sdg_goals=11/)

    within(".js-resources-list") do
      expect(page).to have_content "Stadtpark Nord"
      expect(page).to have_no_content "Radweg Mitte"
    end

    expect(same_page?).to be true
  end

  it "offers only the targets of the chosen goals, under a label of their own" do
    visit projekts_path(sdg_goals: "15")

    expect(page).to have_select("select_target", with_options: ["15.1"])
    expect(page).to have_no_css("#select_target option", text: "11.7")
    expect(page).to have_css("label[for='select_target']")
  end
end

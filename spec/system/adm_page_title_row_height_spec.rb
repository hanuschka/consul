require "rails_helper"

describe "Height of the title row in /adm", type: :system do
  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt, name: "Stadtpark") }

  before { login_as(admin) }

  def top_of(selector)
    page.evaluate_script(
      "document.querySelector('#{selector}').getBoundingClientRect().top + window.scrollY"
    ).round(1)
  end

  def bottom_of(selector)
    page.evaluate_script(
      "document.querySelector('#{selector}').getBoundingClientRect().bottom + window.scrollY"
    ).round(1)
  end

  def visit_tab_without_button
    visit visibility_adm_projekts_projekt_path(projekt)

    expect(page).to have_css("nav.adm-tabs a.adm-tab.active",
                             text: I18n.t("adm.projekts.projekts.tabs.visibility"))
    expect(page).to have_no_css(".adm-page-title-row .kern-btn")
  end

  it "keeps the tab bar in place between a page with and a page without a button" do
    visit details_adm_projekts_projekt_path(projekt)
    expect(page).to have_css(".adm-page-title-row .kern-btn",
                             text: I18n.t("adm.projekts.projekts.copy.action"))
    with_button = top_of("nav.adm-tabs")

    visit_tab_without_button

    expect(top_of("nav.adm-tabs")).to eq with_button
  end

  it "leaves the tab bar of a page without a button where it was" do
    visit_tab_without_button

    expect(top_of("nav.adm-tabs") - bottom_of("hr.kern-divider")).to be_within(1).of(73.2)
  end

  it "still opens the hint below the title and moves the tab bar down" do
    visit_tab_without_button
    closed = top_of("nav.adm-tabs")
    title = top_of("h1.adm-page-title")

    find(".adm-hint__toggle").click

    hint = I18n.t("adm.projekts.projekts.visibility.hint_text")
    expect(page).to have_css(".adm-hint__panel", text: hint[0, 40])
    expect(top_of("h1.adm-page-title")).to eq title
    expect(top_of("nav.adm-tabs")).to be > closed + 20
    expect(top_of(".adm-hint__panel")).to be >= bottom_of("h1.adm-page-title")
  end
end

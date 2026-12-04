require "rails_helper"

# On a phone the bar of a list keeps the search and the button "Filter"; the sorting and the
# switches stand in a line of their own below it, the number of entries below them. Content
# has to reflow at a width of 320 px.
describe "Toolbar of a list on a narrow phone", type: :system do
  before do
    Setting["process.municipal_plans"] = "active"
    create(:municipal_plan, :published, title: "Bridge in the park")
  end

  after { page.driver.browser.manage.window.resize_to(1200, 800) }

  def sideways_overflow
    page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
  end

  def box(selector)
    page.evaluate_script("(function(r) { return [r.top, r.bottom, r.left, r.right]; })" \
                         "(document.querySelector('#{selector}').getBoundingClientRect())")
  end

  it "does not scroll sideways with a long name of the chosen sorting" do
    page.driver.browser.manage.window.resize_to(320, 700)

    visit municipal_plans_path

    expect(page).to have_css(".list-toolbar .dropdown-select-menu-toggle")
    page.execute_script(<<~JS)
      document.querySelector(".list-toolbar .dropdown-select-menu-toggle").textContent =
        "Redaktionelle Reihenfolge der Vorhaben";
    JS

    expect(sideways_overflow).to be <= 0
  end

  it "puts the sorting below the search and the number of entries below the sorting" do
    page.driver.browser.manage.window.resize_to(390, 800)

    visit municipal_plans_path

    expect(page).to have_css(".js-list-filter-button:not([hidden])")

    search = box(".list-toolbar--main")
    sorting = box(".list-toolbar--controls")
    count = box(".list-toolbar--count")

    expect(sorting[0]).to be >= search[1]
    expect(count[0]).to be >= sorting[1] - 1
  end
end

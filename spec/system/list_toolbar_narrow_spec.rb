require "rails_helper"

# On a narrow phone the sorting of a list goes below its label instead of pushing the page
# sideways: content has to reflow at a width of 320 px.
describe "Toolbar of a list on a narrow phone", type: :system do
  before do
    Setting["process.municipal_plans"] = "active"
    create(:municipal_plan, :published, title: "Bridge in the park")
  end

  after { page.driver.browser.manage.window.resize_to(1200, 800) }

  def sideways_overflow
    page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
  end

  it "does not scroll sideways with a long name of the chosen sorting" do
    page.driver.browser.manage.window.resize_to(320, 700)

    visit municipal_plans_path

    expect(page).to have_css(".resources-list--filter .dropdown-select-menu-toggle")
    page.execute_script(<<~JS)
      document.querySelector(".resources-list--filter .dropdown-select-menu-toggle").textContent =
        "Redaktionelle Reihenfolge";
    JS

    expect(sideways_overflow).to be <= 0

    title = find(".resources-list--filter-title")
    toggle = find(".resources-list--filter .dropdown-select-menu-toggle")
    boxes = page.evaluate_script(<<~JS, title, toggle)
      [arguments[0].getBoundingClientRect().bottom, arguments[1].getBoundingClientRect().top]
    JS

    expect(boxes.last).to be >= boxes.first - 1
  end
end

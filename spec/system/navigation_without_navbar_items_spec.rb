require "rails_helper"

describe "Main menu without navbar items", type: :system do
  let(:bar) { ".header--navigation .content-items" }

  def projekt_in_menu(name, **attributes)
    create(:projekt, name: name, show_in_navigation: true, **attributes)
  end

  # Left edge, right edge and top of every visible entry of the bar
  def entry_boxes
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("#{bar} li.nav-element.top-level-item")).filter(function(li) {
        return li.offsetParent;
      }).map(function(li) {
        var box = li.getBoundingClientRect();
        return [Math.round(box.left), Math.round(box.right), Math.round(box.top)];
      })
    JS
  end

  after { page.driver.browser.manage.window.resize_to(1200, 800) }

  it "shows the projects as entries with room around their names" do
    projekt_in_menu("Town square")
    projekt_in_menu("Reading cafe")

    visit proposals_path

    within(bar) do
      expect(page).to have_link "Town square"
      expect(page).to have_link "Reading cafe"
    end

    padding = page.evaluate_script(<<~JS)
      parseFloat(getComputedStyle(document.querySelector("#{bar} li.top-level-item > .flyout-item-name > a")).paddingLeft)
    JS

    expect(padding).to be >= 8
    expect(entry_boxes.map(&:last).uniq.size).to eq 1
    entry_boxes.each_cons(2) { |left, right| expect(right.first).to be >= left.second }
  end

  it "keeps one row and moves what does not fit behind an overflow entry" do
    8.times { |n| projekt_in_menu("Participation project number #{n + 1}") }
    page.driver.browser.manage.window.resize_to(1000, 800)

    visit proposals_path

    expect(page).to have_css "#{bar} li.navbar-more-item", visible: :visible
    expect(page).to have_css "#{bar} li.navbar-more-item ul.nav-flyout-block li.nav-element", visible: :all, minimum: 1
    expect(entry_boxes.map(&:last).uniq.size).to eq 1
  end

  it "walks into the card of an entry with the arrow keys" do
    parent = projekt_in_menu("Climate plan")
    projekt_in_menu("Cycle paths", parent: parent)

    visit proposals_path

    find("#{bar} li.top-level-item > .flyout-item-name > a", text: "Climate plan").send_keys(:down)

    expect(page).to have_css "#{bar} ul.nav-flyout-block a:focus", text: "Cycle paths"
  end

  it "shows the entries with an icon in the phone menu" do
    projekt_in_menu("Town square")
    page.driver.browser.manage.window.resize_to(390, 844)

    visit proposals_path
    find(".js-toggle-mobile-menu").click

    within("#responsive-menu") do
      expect(page).to have_css "li.top-level-item > .flyout-item-name > a", text: "Town square"
      expect(page).to have_css "li.top-level-item > .flyout-item-name > a .navbar-item-icon[aria-hidden='true'] svg"
    end
  end

  # With a mouse the pointer enters the entry before the click: that alone must not open the submenu,
  # otherwise the click closes it again.
  it "opens a submenu of the phone menu with the first click on its arrow" do
    parent = projekt_in_menu("Climate plan")
    projekt_in_menu("Cycle paths", parent: parent)
    page.driver.browser.manage.window.resize_to(390, 844)

    visit proposals_path
    find(".js-toggle-mobile-menu").click

    within("#responsive-menu") do
      expect(page).not_to have_link "Cycle paths"

      find("li.top-level-item > button.js-toggle-mobile-flyout-item").click

      expect(page).to have_link "Cycle paths"
      expect(page).to have_css "li.top-level-item[aria-expanded='true'] > button[aria-expanded='true']"
    end
  end

  # The pattern the help for content blocks gives: the arrow is a div with a label.
  # A label needs a role, and what is announced as a button answers to Enter and Space.
  it "treats the arrow of an entry written in a content block as a button" do
    SiteCustomization::ContentBlock.create!(
      name: "subnavigation_left_mobile",
      locale: SiteCustomization::ContentBlock.canonical_locale,
      body: <<~HTML
        <li class="nav-element top-level-item js-access-top-level-menu js-prevent-key-scroll" aria-expanded="false">
          <div class="flyout-item-name projekt-name">Your contributions</div>
          <div class="nav-toggle-arrow js-toggle-mobile-flyout-item focusable" tabindex="0"
               aria-label="Show your contributions" aria-expanded="false"></div>
          <ul class="nav-flyout-block">
            <li class="nav-element flyout-item"><a href="/proposals">All proposals</a></li>
          </ul>
        </li>
      HTML
    )
    page.driver.browser.manage.window.resize_to(390, 844)

    visit proposals_path
    find(".js-toggle-mobile-menu").click

    within("#responsive-menu") do
      arrow = find("li.top-level-item > div.js-toggle-mobile-flyout-item[aria-label='Show your contributions']")

      expect(arrow[:role]).to eq "button"
      expect(arrow[:"aria-expanded"]).to eq "false"
      expect(page).not_to have_link "All proposals"

      arrow.send_keys(:enter)

      expect(page).to have_link "All proposals"
      expect(arrow[:"aria-expanded"]).to eq "true"

      arrow.send_keys(:space)

      expect(page).not_to have_link "All proposals"
      expect(arrow[:"aria-expanded"]).to eq "false"
    end
  end

  # The pattern of the help today: the arrow is a button. Saving a content block drops its state,
  # so the page sets it.
  it "announces the state of an arrow written as a button in a content block" do
    SiteCustomization::ContentBlock.create!(
      name: "subnavigation_left_mobile",
      locale: SiteCustomization::ContentBlock.canonical_locale,
      body: <<~HTML
        <li class="nav-element top-level-item js-access-top-level-menu js-prevent-key-scroll">
          <div class="flyout-item-name projekt-name">Your contributions</div>
          <button type="button" class="nav-toggle-arrow js-toggle-mobile-flyout-item"
                  aria-label="Show your contributions"></button>
          <ul class="nav-flyout-block">
            <li class="nav-element flyout-item"><a href="/proposals">All proposals</a></li>
          </ul>
        </li>
      HTML
    )
    page.driver.browser.manage.window.resize_to(390, 844)

    visit proposals_path
    find(".js-toggle-mobile-menu").click

    within("#responsive-menu") do
      arrow = find("li.top-level-item > button.js-toggle-mobile-flyout-item[aria-label='Show your contributions']")

      expect(arrow[:"aria-expanded"]).to eq "false"
      expect(arrow[:role]).to be_blank

      arrow.click

      expect(page).to have_link "All proposals"
      expect(arrow[:"aria-expanded"]).to eq "true"
    end
  end
end

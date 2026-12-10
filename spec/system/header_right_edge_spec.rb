require "rails_helper"

describe "Buttons at the right end of the header", type: :system do
  let!(:initial_window_size) { Capybara.current_window.size }

  after { Capybara.current_window.resize_to(*initial_window_size) }

  def resize_viewport_to(width)
    window = Capybara.current_window
    window.resize_to(width, 800)
    missing_width = width - page.evaluate_script("window.innerWidth")

    if missing_width.nonzero?
      window.resize_to(width + missing_width, 800)
    end

    expect(page).to have_css ".top-bar"
    expect(page.evaluate_script("window.innerWidth")).to eq width
  end

  # Space between the right edge of the element and the right edge of the window
  def gap_to_right_edge(selector)
    page.evaluate_script(<<~JS)
      Math.round(window.innerWidth - document.querySelector("#{selector}").getBoundingClientRect().right)
    JS
  end

  context "for a visitor" do
    before { visit proposals_path }

    it "keeps the sign-in button at the right edge on medium-wide windows" do
      [800, 1000, 1190].each do |width|
        resize_viewport_to(width)

        expect(page).to have_link "Sign in", class: "sign-in-button"
        expect(gap_to_right_edge(".header--account-buttons .sign-in-button")).to be < 50, "at #{width} px"
      end
    end

    it "keeps the sign-in button at the right edge on wide windows" do
      resize_viewport_to(1400)

      expect(gap_to_right_edge(".header--account-buttons .sign-in-button")).to be < 140
    end

    it "keeps the phone layout with the menu button" do
      resize_viewport_to(390)

      expect(page).to have_css ".js-toggle-mobile-menu", visible: :visible
      expect(page).not_to have_css ".header--account-buttons .sign-in-button", visible: :visible
    end
  end

  context "on the home page" do
    before { visit root_path }

    it "keeps the sign-in button at the right edge on medium-wide windows" do
      [800, 1190].each do |width|
        resize_viewport_to(width)

        expect(gap_to_right_edge(".header--account-buttons .sign-in-button")).to be < 50, "at #{width} px"
      end
    end
  end

  context "for a signed-in user with the language switch" do
    before do
      Setting["extended_feature.general.language_switcher_in_menu"] = true
      login_as(create(:user))
      visit proposals_path
    end

    it "keeps the language switch and the account menu at the right edge on medium-wide windows" do
      [800, 1000, 1190].each do |width|
        resize_viewport_to(width)

        expect(page).to have_css ".header--navigation .locale-menu--toggle", visible: :visible
        expect(gap_to_right_edge(".header--navigation .account-admin-items")).to be < 50, "at #{width} px"
      end
    end
  end
end

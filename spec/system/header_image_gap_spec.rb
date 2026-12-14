require "rails_helper"

describe "Gap between the header image and the content", type: :system do
  let!(:initial_window_size) { Capybara.current_window.size }

  after { Capybara.current_window.resize_to(*initial_window_size) }

  def resize_viewport_to(width)
    window = Capybara.current_window
    window.resize_to(width, 900)
    missing_width = width - page.evaluate_script("window.innerWidth")

    if missing_width.nonzero?
      window.resize_to(width + missing_width, 900)
    end

    expect(page.evaluate_script("window.innerWidth")).to eq width
  end

  # From the lower edge of the header image to the start of the main column
  def gap_below_header_image
    expect(page).to have_css ".homepage-image-header"
    expect(page).to have_css "main.welcome-page .main-column", visible: :all

    page.evaluate_script(<<~JS)
      Math.round(
        document.querySelector("main.welcome-page .main-column").getBoundingClientRect().top -
        document.querySelector(".homepage-image-header").getBoundingClientRect().bottom
      )
    JS
  end

  shared_examples "a slim gap below the header image" do
    it "starts the content 40 px below the header image on a wide window" do
      visit path
      resize_viewport_to(1280)

      expect(gap_below_header_image).to be_within(4).of(40)
    end

    it "keeps the same gap on a tablet" do
      visit path
      resize_viewport_to(1000)

      expect(gap_below_header_image).to be_within(4).of(40)
    end

    it "keeps the gap at most 40 px on a phone" do
      visit path
      resize_viewport_to(390)

      expect(gap_below_header_image).to be <= 40
    end
  end

  context "on the home page" do
    let(:path) { root_path }

    it_behaves_like "a slim gap below the header image"
  end

  context "on a landing page" do
    let(:path) { "/mobilitaet" }

    before do
      SiteCustomization::Page.create!(
        title: "Mobilität", slug: "mobilitaet", status: "published", landing: true
      )
    end

    it_behaves_like "a slim gap below the header image"
  end

  context "on a page without a header image" do
    it "keeps the gap below the menu" do
      visit proposals_path
      resize_viewport_to(1280)

      expect(page).not_to have_css ".homepage-image-header"
      expect(page.evaluate_script("getComputedStyle(document.querySelector('main')).paddingTop")).to eq "30px"
    end
  end
end

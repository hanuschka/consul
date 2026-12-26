require "rails_helper"

describe "The look of the project head", type: :system do
  let(:projekt) { create(:projekt) }
  let(:custom_page) { projekt.page }
  let!(:initial_window_size) { Capybara.current_window.size }

  after { Capybara.current_window.resize_to(*initial_window_size) }

  before do
    custom_page.update!(title: "Stadtpark", subtitle: "Ein Park für alle", status: "published")
    Setting["brand_color"] = "#00a0af"
  end

  def attach_picture
    image = custom_page.build_image(user: create(:user))
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)
  end

  def choose_plain_head
    Setting["extended_option.general.projekt_head_style"] = "plain"
  end

  def open_page(width)
    window = Capybara.current_window
    window.resize_to(width, 900)
    visit page_path(custom_page.slug)
    missing_width = width - page.evaluate_script("window.innerWidth")
    window.resize_to(width + missing_width, 900) if missing_width.nonzero?

    expect(page.evaluate_script("window.innerWidth")).to eq width
    expect(page).to have_css(".custom-page--banner-title", text: "Stadtpark")
  end

  def style(selector, property, pseudo = nil)
    page.evaluate_script(
      "getComputedStyle(document.querySelector(#{selector.to_json}), #{pseudo.to_json})[#{property.to_json}]"
    )
  end

  def box(selector)
    page.evaluate_script(<<~JS)
      (function() {
        var box = document.querySelector(#{selector.to_json}).getBoundingClientRect();
        return [box.left, box.top, box.width, box.height].map(Math.round);
      })()
    JS
  end

  def expect_flat_surface
    expect(style(".custom-page--banner", "backgroundImage")).to eq "none"
    expect(style(".custom-page--banner", "backgroundColor")).not_to eq "rgba(0, 0, 0, 0)"
    expect(style(".custom-page--banner", "display", "::before")).to eq "none"
  end

  [1280, 400].each do |width|
    describe "at #{width}px" do
      it "keeps gradient, pattern and fade by default" do
        attach_picture

        open_page(width)

        expect(style(".custom-page--banner", "backgroundImage")).to include "linear-gradient"
        expect(style(".custom-page--banner", "display", "::before")).to eq "block"
        expect(style(".custom-page--banner .resource-image--main", "maskImage")).to include "linear-gradient"
      end

      it "shows one flat colour and the picture up to its edge, everything in its place" do
        attach_picture
        places = %w[.custom-page--banner .custom-page--banner-title .custom-page--banner-image]

        open_page(width)
        before = places.map { |place| box(place) }

        choose_plain_head
        open_page(width)

        expect_flat_surface
        expect(style(".custom-page--banner .resource-image--main", "maskImage")).to eq "none"
        expect(places.map { |place| box(place) }).to eq before
      end

      it "shows the flat colour without a picture, to visitors and in the studio" do
        choose_plain_head

        open_page(width)

        expect(page).to have_no_css(".custom-page--banner-image")
        expect_flat_surface

        login_as(create(:administrator).user)
        open_page(width)

        expect(page).to have_css(".custom-page--banner-empty")
        expect_flat_surface
      end
    end
  end

  it "takes the tint of the landing page the project belongs to" do
    choose_plain_head
    open_page(1280)
    own = style(".custom-page--banner", "backgroundColor")

    landing_page = SiteCustomization::Page.create!(title: "Mobil", slug: "mobil", status: "published",
                                                   landing: true, brand_color: "#c00000")
    projekt.update!(landing_page: landing_page)
    open_page(1280)

    expect(style(".custom-page--banner", "backgroundColor")).not_to eq own
  end
end

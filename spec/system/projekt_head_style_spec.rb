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

  def choose(style)
    Setting["extended_option.general.projekt_head_style"] = style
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

  def expect_surface(pattern:)
    expect(style(".custom-page--banner", "backgroundImage")).to include "linear-gradient"
    expect(style(".custom-page--banner", "display", "::before")).to eq(pattern ? "block" : "none")
  end

  def expect_edge(soft:)
    mask = style(".custom-page--banner .resource-image--main", "maskImage")

    expect(mask).to(soft ? include("linear-gradient") : eq("none"))
  end

  [1280, 400].each do |width|
    describe "at #{width}px" do
      it "keeps pattern and soft edge by default, the other looks leave everything in its place" do
        attach_picture
        places = %w[.custom-page--banner .custom-page--banner-title .custom-page--banner-image]

        open_page(width)

        expect_surface(pattern: true)
        expect_edge(soft: true)
        before = places.map { |place| box(place) }

        { "plain_clear" => [false, false], "plain_soft" => [false, true],
          "pattern_clear" => [true, false] }.each do |look, (pattern, soft)|
          choose(look)
          open_page(width)

          expect_surface(pattern: pattern)
          expect_edge(soft: soft)
          expect(places.map { |place| box(place) }).to eq before
        end
      end

      it "shows the plain surface without a picture, to visitors and in the studio" do
        choose("plain_clear")

        open_page(width)

        expect(page).to have_no_css(".custom-page--banner-image")
        expect_surface(pattern: false)

        login_as(create(:administrator).user)
        open_page(width)

        expect(page).to have_css(".custom-page--banner-empty")
        expect_surface(pattern: false)
      end
    end
  end

  it "takes the tint of the landing page the project belongs to" do
    choose("plain_clear")
    open_page(1280)
    own = style(".custom-page--banner", "backgroundImage")

    landing_page = SiteCustomization::Page.create!(title: "Mobil", slug: "mobil", status: "published",
                                                   landing: true, brand_color: "#c00000")
    projekt.update!(landing_page: landing_page)
    open_page(1280)

    expect(style(".custom-page--banner", "backgroundImage")).not_to eq own
  end
end

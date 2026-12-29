require "rails_helper"

describe "Foundation visibility classes in content blocks", type: :system do
  let(:projekt) { create(:projekt, name: "Stadtpark") }
  let(:variant_texts) do
    {
      "show-for-large" => "Shown from large",
      "hide-for-large" => "Hidden from large",
      "show-for-xlarge" => "Shown from xlarge",
      "hide-for-xlarge" => "Hidden from xlarge",
      "show-for-xxlarge" => "Shown from xxlarge",
      "hide-for-xxlarge" => "Hidden from xxlarge",
      "show-for-xlarge-only" => "Shown for xlarge only",
      "hide-for-xlarge-only" => "Hidden for xlarge only"
    }
  end
  let(:body) do
    variant_texts.map { |class_name, text| "<p class=\"#{class_name}\">#{text}</p>" }.join
  end
  let!(:initial_window_size) { Capybara.current_window.size }

  after { Capybara.current_window.resize_to(*initial_window_size) }

  def resize_viewport_to(width)
    window = Capybara.current_window
    window.resize_to(width, 800)
    missing_width = width - page.evaluate_script("window.innerWidth")

    if missing_width.nonzero?
      window.resize_to(width + missing_width, 800)
    end

    expect(page.evaluate_script("window.innerWidth")).to eq width
  end

  def expect_only_visible(*visible_class_names)
    variant_texts.each do |class_name, text|
      if visible_class_names.include?(class_name)
        expect(page).to have_content text
      else
        expect(page).not_to have_content text
      end
    end
  end

  shared_examples "switching the xlarge variants at 1200 px" do
    it "shows only the hide-for-xlarge element up to 1199 px and only the show-for-xlarge element from 1200 px" do
      resize_viewport_to(1199)

      expect_only_visible("show-for-large", "hide-for-xlarge", "hide-for-xxlarge", "hide-for-xlarge-only")

      resize_viewport_to(1200)

      expect_only_visible("show-for-large", "show-for-xlarge", "hide-for-xxlarge", "show-for-xlarge-only")
    end
  end

  context "on a projekt page" do
    before { create(:site_customization_content_block, projekt: projekt, body: body) }

    context "as a citizen" do
      before { visit page_path(projekt.page.slug) }

      it "switches every variant at its own breakpoint" do
        resize_viewport_to(1023)

        expect_only_visible("hide-for-large", "hide-for-xlarge", "hide-for-xxlarge", "hide-for-xlarge-only")

        resize_viewport_to(1024)

        expect_only_visible("show-for-large", "hide-for-xlarge", "hide-for-xxlarge", "hide-for-xlarge-only")

        resize_viewport_to(1199)

        expect_only_visible("show-for-large", "hide-for-xlarge", "hide-for-xxlarge", "hide-for-xlarge-only")

        resize_viewport_to(1200)

        expect_only_visible("show-for-large", "show-for-xlarge", "hide-for-xxlarge", "show-for-xlarge-only")

        resize_viewport_to(1439)

        expect_only_visible("show-for-large", "show-for-xlarge", "hide-for-xxlarge", "show-for-xlarge-only")

        resize_viewport_to(1440)

        expect_only_visible("show-for-large", "show-for-xlarge", "show-for-xxlarge", "hide-for-xlarge-only")
      end
    end

    context "as an administrator" do
      before do
        login_as(create(:administrator).user)
        visit page_path(projekt.page.slug)
      end

      include_examples "switching the xlarge variants at 1200 px"
    end
  end

  context "on the home page" do
    before do
      SiteCustomization::ContentBlock.custom_block_for("home_page_1").update!(body: body)
      visit root_path
    end

    include_examples "switching the xlarge variants at 1200 px"
  end
end

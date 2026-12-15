require "rails_helper"

describe "Spacing of the hints for empty content blocks", type: :system do
  let!(:initial_window_size) { Capybara.current_window.size }
  let(:block_ids) { {} }

  def home_page_block(key, body, margin_bottom: 30)
    block = SiteCustomization::ContentBlock.find_or_initialize_by(
      name: "custom", locale: SiteCustomization::ContentBlock.canonical_locale, key: key
    )
    block.update!(body: body)
    block.update_column(:margin_bottom, margin_bottom)
    block_ids[key] = block.id
  end

  before do
    home_page_block("home_page_1", "<p>First text</p>")
    # Blocks saved before the spacing setting existed have no stored gap
    home_page_block("home_page_1a", "<p>Second text</p>", margin_bottom: nil)
    home_page_block("home_page_2", "", margin_bottom: nil)
    home_page_block("home_page_4", "", margin_bottom: nil)
    home_page_block("home_page_5", "<p>Third text</p>")
    home_page_block("home_page_6", "", margin_bottom: nil)
    home_page_block("home_page_7", "", margin_bottom: nil)
  end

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

  # Space between the boxes of the main column that hold the two blocks. Visitors get
  # the block under its key, editors get it wrapped by the studio under its record id.
  def gap_between(upper_key, lower_key)
    page.evaluate_script(<<~JS)
      (function () {
        var box = function (key, id) {
          var block = document.getElementById(key) ||
            document.querySelector('.custom-content-block-wrapper[data-content-block-id="' + id + '"]');
          return block.closest("main.welcome-page .main-column > *").getBoundingClientRect();
        };
        return Math.round(box("#{lower_key}", #{block_ids[lower_key]}).top -
          box("#{upper_key}", #{block_ids[upper_key]}).bottom);
      })()
    JS
  end

  context "for an admin" do
    before do
      login_as(create(:administrator).user)
      visit root_path

      expect(page).to have_css ".main-column > .content-block-empty-hint-wrap .content-block-empty-hint",
                               count: 4
      expect(page).to have_css ".main-column > .custom-content-block-wrapper", text: "Third text"
    end

    [1280, 390].each do |width|
      it "keeps the gap between content blocks around the hints at #{width} px" do
        resize_viewport_to(width)

        block_gap = gap_between("home_page_1", "home_page_1a")

        expect(block_gap).to eq 30
        expect(gap_between("home_page_1a", "home_page_2")).to eq block_gap
        expect(gap_between("home_page_4", "home_page_5")).to eq block_gap
        expect(gap_between("home_page_5", "home_page_6")).to eq block_gap
      end

      it "separates hints in a row by a small, even gap at #{width} px" do
        resize_viewport_to(width)

        gaps = [gap_between("home_page_2", "home_page_4"), gap_between("home_page_6", "home_page_7")]

        expect(gaps.uniq.size).to eq 1
        expect(gaps.first).to be_between(4, 12)
      end
    end
  end

  context "for a visitor" do
    it "shows no hint and no gap where the empty blocks are" do
      visit root_path

      expect(page).to have_content "Third text"
      expect(page).not_to have_css ".content-block-empty-hint"
      expect(page).not_to have_css ".content-block-empty-hint-wrap"

      upper_margin = page.evaluate_script(
        "parseFloat(getComputedStyle(document.getElementById('home_page_1a')).marginBottom)"
      ).round
      lower_margin = page.evaluate_script(
        "parseFloat(getComputedStyle(document.getElementById('home_page_5')).marginTop)"
      ).round

      expect(gap_between("home_page_1a", "home_page_5")).to eq [upper_margin, lower_margin].max
    end
  end
end

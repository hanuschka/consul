require "rails_helper"

# The tiles of the overview of projects start at the height of the filters beside them while the
# editors wrote no text above them (Tobias, 05.12.2026).
describe "The top of the overview of projects", type: :system do
  let!(:park) { create(:projekt, name: "Stadtpark Nord") }

  def top_of(selector)
    page.evaluate_script("Math.round(document.querySelector('#{selector}').getBoundingClientRect().top)")
  end

  def expect_tiles_at_the_height_of_the_filters
    expect(page).to have_css("#list-filter-box")
    expect(page).to have_css(".projekts-overview-page--projekts-list .js-resources-list .resources-list--items, " \
                             ".projekts-overview-page--projekts-list .js-resources-list ul, " \
                             ".projekts-overview-page--projekts-list .js-resources-list ol")

    list = ".projekts-overview-page--projekts-list .js-resources-list"
    tiles = page.evaluate_script(
      "Math.round(Array.from(document.querySelector('#{list}').children)" \
      ".find(function(el) { return el.getBoundingClientRect().height > 0 }).getBoundingClientRect().top)"
    )

    expect(tiles).to eq top_of("#list-filter-box")
  end

  it "starts the tiles at the height of the filters for a visitor" do
    visit projekts_path

    expect_tiles_at_the_height_of_the_filters
  end

  it "starts the tiles at the height of the filters in the user view of the studio" do
    login_as(create(:administrator).user)
    visit projekts_path

    find(".js-user-view-button").click
    expect(page).to have_css("body.-preview-mode")

    expect_tiles_at_the_height_of_the_filters
  end

  it "keeps the room below a text the editors wrote" do
    create(:site_customization_content_block,
           name: "custom", key: "projekts_index_filter_index_order_all",
           locale: SiteCustomization::ContentBlock.canonical_locale, body: "<p>Alle Vorhaben der Stadt.</p>")

    visit projekts_path

    expect(page).to have_css(".projekts-overview-page--filter-block", text: "Alle Vorhaben der Stadt.")
    margin = page.evaluate_script(
      "getComputedStyle(document.querySelector('.projekts-overview-page--filter-block')).marginBottom"
    )
    expect(margin).to eq "24px"
  end
end

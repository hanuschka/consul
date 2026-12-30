require "rails_helper"

describe ContentCard::SectionComponent, type: :component do
  def key(name, **options)
    I18n.t("custom.content_cards.#{name}", **options)
  end

  it "puts heading, link and paging buttons into one head" do
    render_inline(ContentCard::SectionComponent.new(title: "Current projects", more_url: "/projekts")) { "cards" }

    expect(page).to have_css("section.home-tile.-row .home-tile--head h2.home-tile--title", text: "Current projects")

    link = page.find(".home-tile--side a.home-tile--more")

    expect(link[:href]).to eq "/projekts"
    expect(link.text.strip).to eq key("show_all")
    expect(page).to have_content "cards"
  end

  it "names the link and the buttons after the tile, so several tiles can be told apart" do
    render_inline(ContentCard::SectionComponent.new(title: "Current projects", more_url: "/projekts"))

    expect(page.find("a.home-tile--more")["aria-label"]).to eq key("show_all_of", title: "Current projects")
    expect(page.find(".js-home-tile-prev", visible: :all)["aria-label"]).to eq key("page_back", title: "Current projects")
    expect(page.find(".js-home-tile-next", visible: :all)["aria-label"]).to eq key("page_forward", title: "Current projects")
  end

  it "labels the section with its heading" do
    render_inline(ContentCard::SectionComponent.new(title: "Current projects"))

    expect(page.find("section.home-tile")["aria-labelledby"]).to eq page.find("h2.home-tile--title")[:id]
  end

  it "keeps the paging buttons hidden until the script finds more cards than fit" do
    render_inline(ContentCard::SectionComponent.new(title: "Current projects"))

    expect(page).to have_css(".js-home-tile-arrows[hidden] button[type='button']", count: 2, visible: :all)
  end

  it "has no link without a list to go to" do
    render_inline(ContentCard::SectionComponent.new(title: "Latest contributions"))

    expect(page).not_to have_css("a.home-tile--more")
  end

  it "has no paging buttons when the tile is a list" do
    render_inline(ContentCard::SectionComponent.new(title: "Events", kind: :events, row: false))

    expect(page).to have_css("section.home-tile.-events:not(.-row)")
    expect(page).not_to have_css(".js-home-tile-arrows", visible: :all)
  end

  it "renders a filter into the head" do
    render_inline(ContentCard::SectionComponent.new(title: "My activity")) do |section|
      section.with_filter { "<span class=\"a-filter\">Filter</span>".html_safe }
    end

    expect(page).to have_css(".home-tile--head .home-tile--side .a-filter")
  end
end

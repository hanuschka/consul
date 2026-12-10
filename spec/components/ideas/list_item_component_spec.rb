require "rails_helper"

describe Ideas::ListItemComponent, type: :component do
  before do
    allow(vc_test_controller).to receive(:current_user).and_return(nil)
  end

  it "tells in the pill how long a running idea still runs" do
    idea = create(:idea, :accepted, timeframe: 30)

    render_inline(Ideas::ListItemComponent.new(idea: idea))

    expect(page).to have_css(".resource-item.idea-list-item .resource-item--header .resource-item--pill .fa-clock")
    expect(page).to have_css(".resource-item--pill", text: I18n.t("custom.shared.dates.days_left", count: 30))
    expect(page).not_to have_css(".resource-item--pill", text: I18n.t("ideas.status.active"))
  end

  it "says below the name of the author when the idea came in" do
    idea = create(:idea)

    render_inline(Ideas::ListItemComponent.new(idea: idea))

    expect(page).to have_css(".resource-item--author.-dated .resource-item--author-date time",
                             text: I18n.l(idea.created_at, format: :date_only))
  end

  it "names the status of an idea that does not run" do
    idea = create(:idea)

    render_inline(Ideas::ListItemComponent.new(idea: idea))

    expect(page).to have_css(".resource-item--header .resource-item--pill", text: I18n.t("ideas.status.pending"))
    expect(page).not_to have_css(".resource-item--pill .fa-clock")
  end

  it "keeps the support area as the only footer section" do
    idea = create(:idea, :accepted, timeframe: 30)

    render_inline(Ideas::ListItemComponent.new(idea: idea))

    expect(page).to have_css(".resource-item--footer .supports-container.js-support-holder " \
                             "#support_idea_#{idea.id}.supports.-counter")
    expect(page).not_to have_css(".supports.idea")
    expect(page).not_to have_css(".resource-item--footer .fa-clock")
  end

  def attach_map(map_location)
    map_location.card_image.attach(io: File.open(file_fixture("clippy.jpg")), filename: "map.jpg",
                                   content_type: "image/jpeg",
                                   metadata: { attribution: "© OpenStreetMap contributors" })
  end

  it "shows the map with the place of an idea without photo, the marker by its category" do
    category = Idea::Category.create!(name: "Green spaces", color: "#2e7d32", icon: "tree")
    idea = create(:idea, :accepted, category: category)
    attach_map(create(:map_location, mappable: idea))

    render_inline(Ideas::ListItemComponent.new(idea: idea.reload))

    expect(page).to have_css(".resource-image.-map img.resource-image--main")
    expect(page).to have_css(".resource-image--map-pin .map-icon.icon-tree[style*='#2e7d32']", visible: :all)
    expect(page).not_to have_css(".image-credit-label")
    expect(page).to have_css("li.resource-item[data-map-credit='© OpenStreetMap contributors']" \
                             "[data-map-credit-html='© OpenStreetMap contributors']")
    expect(page).not_to have_css(".resource-image--missing-image-placeholder")
  end

  it "keeps the calm surface for an idea without place" do
    render_inline(Ideas::ListItemComponent.new(idea: create(:idea, :accepted)))

    expect(page).not_to have_css(".resource-image.-map")
  end
end

require "rails_helper"

describe Resources::List::Views do
  def views(cookies = {}, **options)
    described_class.new(cookies, **options)
  end

  it "offers tiles and rows by default and starts with the tiles" do
    expect(views.keys).to eq %w[tiles rows]
    expect(views.current).to eq "tiles"
    expect(views.cookie).to eq "resources_view"
  end

  it "follows the view the visitor chose" do
    expect(views({ "resources_view" => "rows" }).current).to eq "rows"
    expect(views({ "resources_view" => "table" }, available: described_class::ALL).current).to eq "table"
  end

  it "keeps a choice in the cookie the list names" do
    choice = views({ "events_view" => "rows", "resources_view" => "tiles" }, cookie: "events_view")

    expect(choice.current).to eq "rows"
  end

  it "falls back from the table to the rows where a list offers no table" do
    expect(views({ "resources_view" => "table" }).current).to eq "rows"
  end

  it "falls back to the default for any other view the list does not offer" do
    expect(views({ "resources_view" => "calendar" }, default: "rows").current).to eq "rows"
    expect(views({ "resources_view" => "true" }).current).to eq "tiles"
  end

  it "starts with the default a module sets and reads the old start view list as the table" do
    expect(views(available: described_class::ALL, default: "table").current).to eq "table"
    expect(views(available: described_class::ALL, default: "list").current).to eq "table"
    expect(views(default: "table").current).to eq "tiles"
  end

  it "names the standard views with their icon, label and markup" do
    options = views(available: described_class::ALL).options

    expect(options.map(&:icon)).to eq ["fas fa-th-large", "fas fa-table", "fas fa-bars"]
    expect(options.map(&:label)).to eq [I18n.t("custom.list_views.tiles"), I18n.t("custom.list_views.rows"),
                                        I18n.t("custom.list_views.table")]
    expect(options.map(&:markup)).to eq %w[items items table]
  end

  it "takes a view of its own, with a markup of its own unless it names one" do
    calendar = { key: "calendar", icon: "far fa-calendar-alt", label: "Kalender" }
    choice = views({ "events_view" => "calendar" }, available: ["tiles", calendar], cookie: "events_view")

    expect(choice.keys).to eq %w[tiles calendar]
    expect(choice.current_markup).to eq "calendar"
    expect(choice).to be_own
    expect(views(available: ["tiles", calendar])).not_to be_own
  end

  it "gives list and head the class of the view and the rows the class of the wide list" do
    expect(views({ "resources_view" => "rows" }).class_names).to eq %w[-view-rows -wide]
    expect(views.class_names).to eq %w[-view-tiles]
  end

  it "has nothing to switch with only one view" do
    expect(views(available: %w[tiles])).to be_single
    expect(views).not_to be_single
  end
end

require "rails_helper"

# What visitors see once a municipality shows its own goals instead of the UN goals.
describe "Own sustainability goals on the public site", type: :request do
  let!(:climate) { create(:own_sdg_goal, short_code: "Ö1", own_title: "Klima") }
  let!(:land) { create(:own_sdg_goal, short_code: "W5", own_title: "Flächen") }
  let!(:park) { create(:projekt, name: "Stadtpark Nord") }
  let!(:cycle_path) { create(:projekt, name: "Radweg Mitte") }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    set_setting("feature.sdg", true)
    set_setting("sdg.process.projekts", true)
    park.update!(sdg_goal_ids: [SDG::Goal[11].id])
    cycle_path.update!(sdg_goal_ids: [SDG::Goal[11].id])
  end

  def switch_to_own_goals
    set_setting("sdg_own_goals.active", true)
    Projekt.find(park.id).update!(sdg_goal_ids: [climate.id, land.id])
    Projekt.find(cycle_path.id).update!(sdg_goal_ids: [climate.id])
  end

  def html
    Nokogiri::HTML(response.body)
  end

  def icons
    html.css("img.sdg-goal-icon")
  end

  def listed_projekts
    ["Stadtpark Nord", "Radweg Mitte"].select { |name| html.at_css(".js-resources-list").text.include?(name) }
  end

  it "changes nothing until the switch is set" do
    get projekts_path

    expect(icons.map { |icon| icon["alt"] }).to include SDG::Goal[11].code_and_title
    expect(icons.map { |icon| icon["title"] }.compact).to be_empty
    expect(response.body).to include I18n.t("custom.sdg.goals.filter.heading")
    expect(response.body).not_to include "Ö1 Klima"
  end

  it "shows the own goals on cards and filter, named by short code and title" do
    switch_to_own_goals
    get projekts_path

    expect(icons.map { |icon| icon["alt"] }.uniq).to contain_exactly("Ö1 Klima", "W5 Flächen")
    expect(icons.map { |icon| icon["title"] }.uniq).to contain_exactly("Ö1 Klima", "W5 Flächen")
    expect(icons.map { |icon| icon["src"] }.uniq).to contain_exactly(climate.icon_path, land.icon_path)
    expect(response.body).to include I18n.t("custom.sdg.goals.own_heading")
    expect(response.body).not_to include I18n.t("custom.sdg.goals.filter.heading")
  end

  it "uses the heading of the municipality" do
    switch_to_own_goals
    set_setting("sdg_own_goals.heading", "Leitlinien der Stadt")

    get projekts_path

    expect(response.body).to include "Leitlinien der Stadt"
  end

  it "finds a project by each of its goals" do
    switch_to_own_goals

    get projekts_path(sdg_goals: land.code)
    expect(listed_projekts).to eq ["Stadtpark Nord"]

    get projekts_path(sdg_goals: climate.code)
    expect(listed_projekts).to eq ["Stadtpark Nord", "Radweg Mitte"]
  end

  it "ignores a saved link with UN goals instead of showing an empty list" do
    switch_to_own_goals

    get projekts_path(sdg_goals: "11", sdg_targets: "11.2")

    expect(response).to have_http_status(:ok)
    expect(listed_projekts).to eq ["Stadtpark Nord", "Radweg Mitte"]
  end

  it "ignores a saved link with own goals after switching back" do
    get projekts_path(sdg_goals: climate.code)

    expect(listed_projekts).to eq ["Stadtpark Nord", "Radweg Mitte"]
  end

  it "serves the icon to visitors" do
    get climate.icon_path

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq "image/png"
  end

  it "shows the goals on the project page" do
    switch_to_own_goals

    get page_path(park.page.slug)

    expect(icons.map { |icon| icon["alt"] }.uniq).to contain_exactly("Ö1 Klima", "W5 Flächen")
  end

  it "keeps prepared goals private until the switch is set" do
    expect { get sdg_goal_path(climate.code) }.to raise_error(ActiveRecord::RecordNotFound)

    get sdg_goal_path(11)
    expect(response).to have_http_status(:ok)
  end

  it "closes the pages about the UN goals" do
    get sdg_goals_path
    expect(response).to have_http_status(:ok)
    expect(html.css("a[href^='/sdg/goals/']").size).to eq 17

    switch_to_own_goals
    [sdg_goals_path, sdg_goal_path(11), sdg_help_path].each do |path|
      get path
      expect(response).to redirect_to(root_path), path
    end
  end
end

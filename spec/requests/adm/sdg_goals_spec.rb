require "rails_helper"

describe "Adm sustainability goals", type: :request do
  let(:actor) { create(:administrator).user }
  let(:icon) { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/clippy.png"), "image/png") }
  let(:valid_attributes) { { short_code: "Ö1", own_title: "Klima", icon: icon } }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(actor)
  end

  def html
    Nokogiri::HTML(response.body)
  end

  def update_goal(goal, **attributes)
    patch adm_sdg_goal_path(goal), params: { sdg_goal: attributes }
  end

  def create_goal(**attributes)
    post adm_sdg_goals_path, params: { sdg_goal: valid_attributes.merge(attributes) }
  end

  def error_texts
    html.css(".kern-error").map { |error| error.text.squish }
  end

  describe "the list" do
    it "offers the switch, the heading and an empty state" do
      get adm_sdg_goals_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include I18n.t("setting.sdg_own_goals.active")
      expect(response.body).to include I18n.t("setting.sdg_own_goals.heading")
      expect(response.body).to include I18n.t("setting.feature.sdg")
      expect(response.body).to include I18n.t("adm.sdg_goals.index.empty_title")
    end

    it "shows the own goals only and how many projects a deletion touches" do
      goal = create(:own_sdg_goal, short_code: "Ö1", own_title: "Klima")
      projekts = [create(:projekt), create(:projekt)]
      projekts.each { |projekt| SDG::Relation.create!(related_sdg: goal, relatable: projekt) }

      get adm_sdg_goals_path

      rows = html.css("tbody tr[data-sortable-id]")
      expect(rows.size).to eq 1
      expect(rows.first.text).to include("Ö1", "Klima", "2")
      expect(rows.first.at_css("img")["src"]).to eq goal.icon_path
      expect(rows.first.at_css("[data-turbo-confirm]")["data-turbo-confirm"])
        .to eq I18n.t("adm.sdg_goals.index.table.delete_confirm", goal: "Ö1 Klima", count: 2)
    end

    it "is in the menu" do
      get adm_sdg_goals_path

      expect(html.css("a[href='#{adm_sdg_goals_path}']").map { |link| link.text.squish })
        .to include I18n.t("adm.menu.items.application_subitems.sdg_goals")
    end
  end

  describe "creating a goal" do
    it "saves short code, title and icon" do
      expect { create_goal }.to change { SDG::Goal.own.count }.by(1)

      goal = SDG::Goal.own.last
      expect(response).to redirect_to adm_sdg_goals_path
      expect(goal.code_and_title).to eq "Ö1 Klima"
      expect(goal.icon).to be_attached
    end

    it "puts the goal at the requested place" do
      existing = create(:own_sdg_goal)

      create_goal(position: "1")

      expect(SDG::Goal.own.sorted.last).to eq existing
    end

    it "names every missing field" do
      expect { create_goal(short_code: "", own_title: "", icon: nil) }.not_to change { SDG::Goal.count }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(error_texts).to eq [I18n.t("errors.messages.blank")] * 3
    end

    it "says that the short code is taken and keeps the typed title" do
      create(:own_sdg_goal, short_code: "Ö1")

      create_goal(short_code: "ö1")

      expect(response).to have_http_status(:unprocessable_entity)
      expect(error_texts).to eq [I18n.t("activerecord.errors.models.sdg/goal.attributes.short_code.taken")]
      expect(html.at_css("#sdg_goal_own_title")["value"]).to eq "Klima"
    end

    it "ties label and error to the field" do
      create_goal(own_title: "")

      expect(html.at_css("label[for='sdg_goal_own_title']")).to be_present
      expect(html.at_css("#sdg_goal_own_title")["aria-describedby"]).to include "sdg_goal_own_title_error"
    end

    it "cannot create a UN goal" do
      create_goal(own: "0", code: "5")

      expect(SDG::Goal.own.last).to have_attributes(own: true, code: be > 100)
    end
  end

  describe "editing a goal" do
    let!(:goal) { create(:own_sdg_goal, short_code: "Ö1", own_title: "Klima") }

    it "changes the title and keeps the icon" do
      key = goal.icon.key
      update_goal(goal, own_title: "Klimaschutz")

      expect(response).to redirect_to adm_sdg_goals_path
      expect(goal.reload.title).to eq "Klimaschutz"
      expect(goal.icon.key).to eq key
    end

    it "keeps the old icon when the new one is rejected" do
      svg = Rails.root.join("spec/fixtures/files/poi_category_icon.svg")
      update_goal(goal, icon: Rack::Test::UploadedFile.new(svg, "image/svg+xml"))

      expect(response).to have_http_status(:unprocessable_entity)
      expect(error_texts)
        .to eq [I18n.t("activerecord.errors.models.sdg/goal.attributes.icon.invalid_content_type")]
      expect(html.at_css("form img")["src"]).to eq goal.icon_path
      expect(SDG::Goal.find(goal.id).icon.content_type).to eq "image/png"
    end

    it "moves the goal by its position field" do
      other = create(:own_sdg_goal)
      update_goal(goal, position: "2")

      expect(SDG::Goal.own.sorted).to eq [other, goal]
    end

    it "does not open a UN goal" do
      expect { get edit_adm_sdg_goal_path(SDG::Goal[11]) }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  it "deletes a goal together with its assignments" do
    goal = create(:own_sdg_goal)
    SDG::Relation.create!(related_sdg: goal, relatable: create(:projekt))

    expect { delete adm_sdg_goal_path(goal) }.to change { SDG::Relation.count }.by(-1)
    expect(SDG::Goal.own).to be_empty
  end

  it "stores the dragged order" do
    first, second = create(:own_sdg_goal), create(:own_sdg_goal)

    patch reorder_adm_sdg_goals_path, params: { tree: [{ id: second.id }, { id: first.id }] }, as: :json

    expect(response).to have_http_status(:ok)
    expect(SDG::Goal.own.sorted).to eq [second, first]
  end

  context "without administrator rights" do
    let(:actor) { create(:projekt_manager).user }

    it "is closed" do
      goal = create(:own_sdg_goal)

      get adm_sdg_goals_path
      expect(response).not_to have_http_status(:ok)

      create_goal
      delete adm_sdg_goal_path(goal)
      expect(SDG::Goal.own).to eq [goal]
    end
  end
end

require "rails_helper"

describe SDG::Relatable do
  let(:projekt) { create(:projekt) }
  let!(:climate) { create(:own_sdg_goal, short_code: "Ö1", own_title: "Klima") }
  let!(:land) { create(:own_sdg_goal, short_code: "W5", own_title: "Flächen") }

  # Associations are read per request, so every step starts from a fresh record.
  def fresh
    Projekt.find(projekt.id)
  end

  before { projekt.related_sdg_list = "11, 11.2" }

  it "reads and writes the UN list by number" do
    expect(fresh.sdg_goal_list).to eq "11"
    expect(fresh.sdg_target_list).to eq "11.2"
    expect(fresh.related_sdg_list).to eq "11, 11.2"
  end

  it "hides the UN assignments while the own list is active" do
    set_setting("sdg_own_goals.active", true)

    expect(fresh.sdg_goals).to be_empty
    expect(fresh.sdg_targets).to be_empty
    expect(fresh.related_sdgs).to be_empty
  end

  it "brings the assignments of each list back after switching" do
    set_setting("sdg_own_goals.active", true)
    fresh.update!(sdg_goal_ids: [climate.id, land.id])
    expect(fresh.sdg_goal_list).to eq "Ö1, W5"

    set_setting("sdg_own_goals.active", nil)
    expect(fresh.related_sdg_list).to eq "11, 11.2"
    fresh.update!(sdg_goal_ids: [SDG::Goal[11].id, SDG::Goal[13].id])

    set_setting("sdg_own_goals.active", true)
    expect(fresh.related_sdg_list).to eq "Ö1, W5"
  end

  it "keeps the hidden assignments when all visible ones are removed" do
    set_setting("sdg_own_goals.active", true)
    fresh.update!(sdg_goal_ids: [climate.id])
    fresh.update!(sdg_goal_ids: [""])
    expect(fresh.sdg_goals).to be_empty

    set_setting("sdg_own_goals.active", nil)
    expect(fresh.sdg_goal_list).to eq "11"
  end

  it "does not assign a goal of the hidden list by id" do
    fresh.update!(sdg_goal_ids: ["", SDG::Goal[13].id.to_s, climate.id.to_s])

    expect(fresh.sdg_goal_list).to eq "13"
    set_setting("sdg_own_goals.active", true)
    expect(fresh.sdg_goals).to be_empty
  end

  it "writes the own list by short code" do
    set_setting("sdg_own_goals.active", true)
    fresh.related_sdg_list = "W5, Ö1"

    expect(fresh.sdg_goal_list).to eq "Ö1, W5"
    expect { fresh.related_sdg_list = "11" }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "filters by the goals of the active list only" do
    set_setting("sdg_own_goals.active", true)
    fresh.update!(sdg_goal_ids: [climate.id])

    expect(Projekt.by_goal(climate.code)).to eq [projekt]
    expect(Projekt.by_goal(11)).to be_empty
  end

  it "shows the own goals in the order set by the municipality" do
    set_setting("sdg_own_goals.active", true)
    fresh.update!(sdg_goal_ids: [climate.id, land.id])
    land.move_to(1)

    expect(fresh.related_sdgs).to eq [land, climate]
    expect(fresh.sdg_goal_list).to eq "W5, Ö1"
  end
end

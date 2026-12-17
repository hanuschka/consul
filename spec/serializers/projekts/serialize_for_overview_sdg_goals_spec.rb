require "rails_helper"

describe Projekts::SerializeForOverview do
  let(:projekt) { create(:projekt) }

  def sdg_codes
    described_class.call(Projekt.find(projekt.id)).with_indifferent_access[:sdg_codes]
  end

  before { projekt.update!(sdg_goal_ids: [SDG::Goal[11].id, SDG::Goal[3].id]) }

  it "sends the UN goals of a project" do
    expect(sdg_codes).to eq [3, 11]
  end

  it "sends no goals while the municipality shows its own, which the collection does not know" do
    goal = create(:own_sdg_goal)
    set_setting("sdg_own_goals.active", true)
    Projekt.find(projekt.id).update!(sdg_goal_ids: [goal.id])

    expect(sdg_codes).to eq []
  end
end

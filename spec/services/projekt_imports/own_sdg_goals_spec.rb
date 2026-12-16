require "rails_helper"

describe "Own sustainability goals in the AI import" do
  before { create(:own_sdg_goal, short_code: "S1", own_title: "Gesundes Leben") }

  def offered_codes
    ProjektImports::ReferencesBuilder.fetch_sdg_goals.map { |entry| entry["code"] }
  end

  it "offers the UN goals by number" do
    expect(offered_codes).to eq (1..17).map(&:to_s)
    expect(SDG::Goal.active_with_display_codes(%w[11 S1 99]).map(&:display_code)).to eq ["11"]
  end

  it "offers the own goals by short code once they are active" do
    set_setting("sdg_own_goals.active", true)

    expect(offered_codes).to eq ["S1"]
    expect(SDG::Goal.active_with_display_codes(%w[11 S1 99]).map(&:display_code)).to eq ["S1"]
  end
end

require "rails_helper"

describe SDG::RelatedListSelectorComponent do
  let(:projekt) { create(:projekt) }
  let(:component) { SDG::RelatedListSelectorComponent.new(double("form", object: projekt)) }

  it "offers UN goals and targets" do
    expect(component.goals_and_targets.size).to be > 17
  end

  it "offers own goals only, without markup the selector script would insert as HTML" do
    create(:own_sdg_goal, short_code: "S1", own_title: "Leben <img src=x onerror=alert(1)>")
    set_setting("sdg_own_goals.active", true)

    suggestions = component.sdg_related_suggestions

    expect(suggestions.pluck(:value)).to eq ["S1"]
    expect(suggestions.first.values.join).not_to match(/[<>]/)
  end
end

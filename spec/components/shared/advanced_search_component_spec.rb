require "rails_helper"

describe Shared::AdvancedSearchComponent do
  before do
    set_setting("feature.sdg", true)
    set_setting("sdg.process.proposals", true)
    allow_any_instance_of(Shared::AdvancedSearchComponent).to receive(:sdg?).and_return(true)
    create(:own_sdg_goal)
  end

  def goal_label
    render_inline(Shared::AdvancedSearchComponent.new)
    page.find("label[for='advanced_search_goal']", visible: :all).text(:all)
  end

  it "names the goal filter after the list in use" do
    expect(goal_label).to eq I18n.t("shared.advanced_search.goal")

    set_setting("sdg_own_goals.active", true)
    set_setting("sdg_own_goals.heading", "Leitlinien der Stadt")

    expect(goal_label).to eq "Leitlinien der Stadt"
  end
end

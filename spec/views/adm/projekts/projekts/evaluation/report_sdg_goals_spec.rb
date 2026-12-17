require "rails_helper"

# A stored report names its goals by number and title.
describe "Goals in the summary of an evaluation report", type: :view do
  let(:projekt) { create(:projekt) }
  let(:goal) { create(:own_sdg_goal, own_title: "Klima") }
  let!(:evaluation) do
    projekt.create_projekt_evaluation!(
      status: :completed, generated_at: Time.current,
      data: { report_settings: { sdg_goals: [{ code: goal.code, title: goal.title }] }}
    )
  end

  def goals_list
    render partial: "adm/projekts/projekts/evaluation/report_summary_section",
           locals: { evaluation: evaluation, projekt: projekt, phase_palette: view.evaluation_phase_palette }
    Capybara.string(rendered).find(".report-summary--sdg-list")
  end

  it "shows a goal with its icon" do
    list = goals_list

    expect(list).to have_css("li", count: 1, text: "Klima")
    expect(list).to have_css("li img")
  end

  it "still names a goal that was deleted later" do
    goal.destroy!
    list = goals_list

    expect(list).to have_css("li", count: 1, text: "Klima")
    expect(list).not_to have_css("li img")
  end
end

require "rails_helper"

describe "Category of a new point-of-interest pin", type: :system do
  let(:projekt) { create(:projekt, activated: true) }
  let(:phase) do
    ProjektPhase::PointOfInterestPhase.create!(projekt: projekt, active: true,
                                                start_date: 1.week.ago, end_date: 1.week.from_now)
  end
  let!(:crossing) do
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Überquerung",
                                           color: "#004a83", icon: "road")
  end
  let!(:view) do
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Sicht", color: "#4e8f2b", icon: "eye")
  end
  let(:category_field) do
    "input[name='projekt_point_of_interest_pin[projekt_point_of_interest_category_id]']"
  end

  before { login_as(create(:user)) }

  it "sends the category the citizen clicks" do
    visit new_projekt_point_of_interest_pin_path(origin: "projekt", projekt_id: projekt.id,
                                                 projekt_phase_id: phase.id)

    expect(find(category_field, visible: false).value).to eq crossing.id.to_s

    find(".projekt-point-of-interest-category", text: "Sicht").click

    expect(page).to have_css(".projekt-point-of-interest-category.marked", text: "Sicht")
    expect(find(category_field, visible: false).value).to eq view.id.to_s
  end
end

require "rails_helper"

describe ResourcePage::PlaceComponent, type: :component do
  let(:proposal) do
    create(:proposal, title: "A drinking fountain at the north gate").tap do |proposal|
      create(:map_location, mappable: proposal)
      proposal.reload
    end
  end

  it "shows the map as a strip of its own with a name for who does not see it" do
    render_inline(described_class.new(resource: proposal))

    expect(page).to have_css(".dt-detail-place.-alone.not-print > h2.dt-sr",
                             text: I18n.t("custom.shared.detail.place"))
    expect(page).to have_css(".dt-detail-place .map_location[data-keyboard-controls='true']",
                             visible: :all)
    expect(page).to have_css(".dt-detail-place p.dt-detail-place-label[aria-hidden='true']",
                             text: "A drinking fountain at the north gate", visible: :all)
  end

  it "leaves frame and name to a card that holds it" do
    render_inline(described_class.new(resource: proposal, framed: false, heading: false))

    expect(page).to have_css(".dt-detail-place:not(.-alone)")
    expect(page).not_to have_css(".dt-detail-place .dt-sr", visible: :all)
    expect(page).to have_css(".dt-detail-place .map_location", visible: :all)
  end
end

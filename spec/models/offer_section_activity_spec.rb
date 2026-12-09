require "rails_helper"

describe Offer, "activity in the /adm offers area" do
  def activities
    SectionActivity.where(section: "offers", trackable_type: "Offer").order(:id)
  end

  it "logs a new offer once" do
    offer = create(:offer, title: "Malkurs")

    expect(activities.map(&:action)).to eq ["created"]
    expect(activities.last.trackable).to eq offer
    expect(activities.last.metadata["trackable_name"]).to eq "Malkurs"
  end

  it "logs a change to a text kept in the translations" do
    offer = create(:offer, title: "Malkurs")

    offer.update!(title: "Malkurs für Erwachsene")

    expect(activities.map(&:action)).to eq %w[created updated]
    expect(activities.last.metadata["changed_fields"]).to include("title")
    expect(activities.last.metadata["trackable_name"]).to eq "Malkurs für Erwachsene"
  end

  it "logs a change to a plain field" do
    offer = create(:offer)

    offer.update!(contact_email: "kurse@example.org")

    expect(activities.last.action).to eq "updated"
    expect(activities.last.metadata["changed_fields"]).to include("contact_email")
  end

  it "logs nothing when nothing changed" do
    offer = create(:offer)

    offer.update!(title: offer.title)

    expect(activities.map(&:action)).to eq ["created"]
  end
end

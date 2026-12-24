require "rails_helper"

describe FormularFollowUpLetterDeliverability do
  def deliverability(confirmation_field_present: true, selected_count: 2, deliverable_count: 1)
    described_class.new(
      confirmation_field_present: confirmation_field_present,
      selected_count: selected_count,
      deliverable_count: deliverable_count
    )
  end

  it "can be sent once one chosen answer left an address" do
    expect(deliverability).to be_sendable
    expect(deliverability.reason).to be_nil
  end

  it "names the missing confirmation field first, whatever else is missing" do
    expect(deliverability(confirmation_field_present: false, selected_count: 0, deliverable_count: 0).reason)
      .to eq :no_confirmation_field
  end

  it "names the empty choice before the missing addresses" do
    expect(deliverability(selected_count: 0, deliverable_count: 0).reason).to eq :no_recipients
  end

  it "names the missing addresses when answers are chosen" do
    expect(deliverability(deliverable_count: 0).reason).to eq :no_addresses
  end
end

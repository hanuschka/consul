require "rails_helper"

describe ProjektImport::ReviewForm do
  def form(starts_at:, ends_at:)
    described_class.from_overlay("starts_at" => starts_at, "ends_at" => ends_at)
  end

  it "refuses an end date before the start date" do
    review_form = form(starts_at: "2027-03-01", ends_at: "2027-02-28")

    expect(review_form).not_to be_valid
    expect(review_form.errors.details[:ends_at]).to eq [{ error: :before_starts_at }]
  end

  it "accepts a projekt that starts and ends on the same day" do
    expect(form(starts_at: "2027-03-01", ends_at: "2027-03-01")).to be_valid
  end

  it "leaves a missing or unreadable date to the import's warnings" do
    expect(form(starts_at: "2027-03-01", ends_at: "2027-02-30")).to be_valid
    expect(form(starts_at: nil, ends_at: "2027-02-01")).to be_valid
  end
end

require "rails_helper"

describe "Rating a deficiency report" do
  let(:report) { create(:deficiency_report, admin_accepted: true) }
  let(:user) { create(:user) }

  before do
    Setting["process.deficiency_reports"] = true
    Setting["deficiency_reports.allow_voting"] = true
    login_as(user)
  end

  it "answers the card of a list in the look of the cards" do
    post vote_deficiency_report_path(report, value: "yes"), params: { card: "true" }, xhr: true

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("#{ActionView::RecordIdentifier.dom_id(report)}_votes")
    expect(response.body).to include("supports -counter -rating")
    expect(response.body).to include("dt-rate-button -agree -chosen")
    expect(response.body).not_to include("in-favor-against")
    expect(report.reload.cached_votes_up).to eq 1
  end

  it "lets the visitor change sides" do
    report.vote_by(voter: user, vote: "yes")

    post vote_deficiency_report_path(report, value: "no"), params: { card: "true" }, xhr: true

    expect(response.body).to include("dt-rate-button -disagree -chosen")
    expect(response.body).not_to include("dt-rate-button -agree -chosen")
    expect(report.reload.cached_votes_up).to eq 0
    expect(report.cached_votes_down).to eq 1
  end

  it "answers the page of a report in its own look" do
    post vote_deficiency_report_path(report, value: "yes"), xhr: true

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("in-favor-against")
    expect(response.body).not_to include("-rating")
  end
end

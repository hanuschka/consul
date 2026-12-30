require "rails_helper"

# Staff read the internal notes first, on every page of a contribution in /adm.
describe "The internal notes of a contribution in /adm", type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(create(:administrator).user)
  end

  def first_section
    Nokogiri::HTML(response.body).at_css(".adm-detail-section")
  end

  it "come first on the page of a budget proposal, which has no empty section" do
    investment = create(:budget_investment)

    get adm_projekts_phase_budget_investment_path(investment.budget.projekt_phase, investment)

    expect(response).to have_http_status(:ok)
    expect(first_section.at_css("#memos-container")).to be_present
    sections = Nokogiri::HTML(response.body).css(".adm-detail-section")
    expect(sections.map { |section| section.text.strip }).to all(be_present)
  end

  it "come first on the page of a proposal" do
    proposal = create(:proposal)

    get adm_projekts_phase_proposal_path(proposal.projekt_phase, proposal)

    expect(response).to have_http_status(:ok)
    expect(first_section.at_css("#memos-container")).to be_present
  end

  it "come first on the page of an idea" do
    idea = create(:idea)

    get adm_ideas_idea_path(idea)

    expect(response).to have_http_status(:ok)
    expect(first_section.at_css("#memos-container")).to be_present
  end

  it "come first on the page of a deficiency report" do
    report = create(:deficiency_report)

    get adm_deficiency_reports_deficiency_report_path(report)

    expect(response).to have_http_status(:ok)
    expect(first_section.at_css("#memos-container")).to be_present
  end
end

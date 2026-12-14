require "rails_helper"

describe ResourcePage::OfficialAnswerComponent, type: :component do
  it "shows the answer of the administration under a heading that names the section" do
    proposal = create(:proposal)
    proposal.update_column(:official_answer, "<p>We will build it in spring.</p>")

    render_inline(described_class.new(resource: proposal))

    expect(page).to have_css("section.dt-detail-answer[aria-labelledby='answer_proposal_#{proposal.id}']")
    expect(page).to have_css("h2#answer_proposal_#{proposal.id}", text: I18n.t("custom.shared.detail.official_answer"))
    expect(page).to have_css(".dt-detail-answer p", text: "We will build it in spring.")
  end

  it "lists the files that belong to the answer of a report" do
    report = create(:deficiency_report)
    report.official_answer_documents.attach(io: file_fixture("clippy.jpg").open, filename: "answer.jpg")
    report.save!(validate: false)

    render_inline(described_class.new(resource: report))

    expect(page).to have_css("ul.dt-detail-answer--documents li a", text: "answer.jpg")
  end

  it "renders nothing without an answer" do
    render_inline(described_class.new(resource: create(:proposal)))

    expect(page).not_to have_css(".dt-detail-answer")
  end
end

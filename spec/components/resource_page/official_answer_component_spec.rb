require "rails_helper"

describe ResourcePage::OfficialAnswerComponent, type: :component do
  it "says that the administration has answered and opens the answer below" do
    proposal = create(:proposal)
    proposal.update_column(:official_answer, "<p>We will build it in spring.</p>")

    render_inline(described_class.new(resource: proposal))

    expect(page).to have_css("section.dt-detail-answer.-success[aria-labelledby='answer_proposal_#{proposal.id}']")
    expect(page).to have_css("p#answer_proposal_#{proposal.id}", text: I18n.t("custom.shared.detail.official_answer_given"))
    expect(page).to have_css("details summary", text: I18n.t("custom.shared.detail.read_official_answer"))
    expect(page).to have_css(".dt-detail-answer--text p", text: "We will build it in spring.", visible: :all)
  end

  it "lists the files that belong to the answer of a report" do
    report = create(:deficiency_report)
    report.official_answer_documents.attach(io: file_fixture("clippy.jpg").open, filename: "answer.jpg")
    report.save!(validate: false)

    render_inline(described_class.new(resource: report))

    expect(page).to have_css("ul.dt-detail-answer--documents li a", text: "answer.jpg", visible: :all)
  end

  it "renders nothing without an answer" do
    render_inline(described_class.new(resource: create(:proposal)))

    expect(page).not_to have_css(".dt-detail-answer")
  end

  it "stands with a title of its own even without a text" do
    render_inline(described_class.new(resource: create(:proposal), title: "Meets the criteria",
                                      tone: :error, text: ""))

    expect(page).to have_css(".dt-detail-answer.-error .dt-detail-answer--title", text: "Meets the criteria")
    expect(page).not_to have_css("details")
  end

  it "tells a second band of the same entry apart by its name" do
    proposal = create(:proposal)

    render_inline(described_class.new(resource: proposal, name: :review_result, title: "Review result",
                                      tone: :neutral, text: "<p>Built in spring</p>"))

    expect(page).to have_css("section.-neutral[aria-labelledby='review_result_proposal_#{proposal.id}']")
    expect(page).to have_css("p#review_result_proposal_#{proposal.id}", text: "Review result")
  end
end

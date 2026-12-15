require "rails_helper"

# The page on which whoever filed a report says how it was handled: one card, each question
# with options a named group, each text field with its question as the label.
describe "Feedback on how a deficiency report was handled", type: :request do
  let(:author) { create(:user) }
  let(:report) { create(:deficiency_report, author: author) }

  before do
    Setting["process.deficiency_reports"] = true
    login_as(author)
  end

  def page
    Nokogiri::HTML(response.body)
  end

  def card
    page.at_css(".dr-feedback--card")
  end

  it "asks every question inside one card" do
    get new_deficiency_report_feedback_form_path(report)

    expect(response).to have_http_status(:ok)
    expect(card.at_css("h1").text).to include(I18n.t("custom.deficiency_reports.feedback_form.new.title"))
    expect(card.css("fieldset.dr-feedback--question > legend").size).to eq 4
    expect(card.css("textarea").size).to eq 2
    expect(card.at_css("input[type=submit]")).to be_present
    expect(card.css("[style]")).to be_empty
  end

  it "names every text field by its question" do
    get new_deficiency_report_feedback_form_path(report)

    card.css("textarea").each do |field|
      expect(card.at_css("label[for='#{field["id"]}']").text.strip).to be_present
    end
  end

  it "offers the stars in reading order and says the value of each" do
    get new_deficiency_report_feedback_form_path(report)

    stars = card.css(".star-rating").first

    expect(card.css(".star-rating").size).to eq 3
    expect(stars.css("input[type=radio]").map { |star| star["value"] }).to eq %w[1 2 3 4 5]
    expect(stars.css("label .show-for-sr").map { |text| text.text.strip })
      .to eq((1..5).map { |number| I18n.t("custom.forms.star_rating.option", number: number, scale: 5) })
    expect(stars.css("label").map { |label| label["for"] }).to eq(stars.css("input").map { |star| star["id"] })
  end

  it "comes back with the message at the group when the first question is left open" do
    post deficiency_report_feedback_form_path(report),
         params: { deficiency_report_feedback_form: { resolved: "true", what_liked_note: "Schnelle Antwort" } }

    group = page.at_css("fieldset.dr-feedback--question.-invalid")
    error = page.at_css("#overall_satisfaction_error")

    expect(group["aria-describedby"]).to eq "overall_satisfaction_error"
    expect(error.text).to include(I18n.t("custom.deficiency_reports.feedback_form.new.errors.overall_satisfaction"))
    expect(error["role"]).to eq "alert"
    expect(error.attribute("autofocus")).to be_present
    expect(page.at_css("textarea[name*=what_liked_note]").text).to include("Schnelle Antwort")
    expect(DeficiencyReport::FeedbackForm.count).to eq 0
  end

  it "shows no message while nothing was sent" do
    get new_deficiency_report_feedback_form_path(report)

    expect(page.at_css("#overall_satisfaction_error")).to be_nil
    expect(page.at_css("fieldset.-invalid")).to be_nil
    expect(page.at_css("fieldset.dr-feedback--question")["aria-describedby"]).to be_nil
  end

  it "stores the answers and leads back to the report" do
    post deficiency_report_feedback_form_path(report),
         params: { deficiency_report_feedback_form: { overall_satisfaction: 4, response_time_satisfaction: 2,
                                                      resolved: "false", what_improve_note: "Schneller antworten" }}

    feedback = report.reload.feedback_form

    expect(response).to redirect_to(deficiency_report_path(report))
    expect(feedback.overall_satisfaction).to eq 4
    expect(feedback.response_time_satisfaction).to eq 2
    expect(feedback.resolved).to be false
    expect(feedback.what_improve_note).to eq "Schneller antworten"
  end

  it "takes no feedback from somebody who did not file the report" do
    login_as(create(:user))

    post deficiency_report_feedback_form_path(report),
         params: { deficiency_report_feedback_form: { overall_satisfaction: 5 }}

    expect(DeficiencyReport::FeedbackForm.count).to eq 0
  end
end

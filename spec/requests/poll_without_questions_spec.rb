require "rails_helper"

# A poll without questions asks nothing: no step line, no back and next, nothing to
# close. The page says so in one line.
describe "Poll without questions", type: :request do
  let(:poll) { create(:poll) }

  before { login_as(create(:user)) }

  def page
    Nokogiri::HTML(response.body)
  end

  [true, false].each do |wizard|
    context "with the wizard #{wizard ? "on" : "off"}" do
      before do
        poll.projekt_phase.settings
            .find_or_create_by!(key: "feature.resource.wizard_mode")
            .update!(value: wizard ? "active" : "")
      end

      it "is in the mode named" do
        expect(poll.reload.in_wizard_mode?).to be(wizard)
      end

      it "shows the line and neither counter nor buttons" do
        get poll_path(poll)

        expect(response).to have_http_status(:ok)
        expect(page.at_css(".dt-poll-access.-no-questions").text)
          .to include(I18n.t("custom.polls.detail.no_questions"))
        expect(page.css(".dt-poll-questions, .dt-poll-step, .dt-poll-nav, .js-poll-closing-note")).to be_empty
      end

      it "keeps the questions and leaves the line out once there is a question" do
        question = create(:poll_question, poll: poll)
        create(:poll_question_answer, question: question)

        get poll_path(poll)

        expect(page.css(".dt-poll-questions").size).to eq(1)
        expect(page.css(".dt-poll-access.-no-questions")).to be_empty
      end
    end
  end

  it "leaves the line out after the end, where the card of the ended poll stands" do
    poll.projekt_phase.update_columns(start_date: 10.days.ago, end_date: 2.days.ago)
    poll.update_columns(starts_at: 10.days.ago, ends_at: 2.days.ago)

    get poll_path(poll)

    expect(page.css(".dt-poll-access.-no-questions")).to be_empty
    expect(page.css(".dt-poll-access.-ended").size).to eq(1)
  end
end

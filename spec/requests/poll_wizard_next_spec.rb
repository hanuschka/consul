require "rails_helper"

describe "Next question of a poll in wizard mode", type: :request do
  let(:poll) { create(:poll) }
  let!(:first_question) { create_question(1) }
  let!(:second_question) { create_question(2) }

  before { login_as(create(:administrator).user) }

  def create_question(given_order)
    question = create(:poll_question, poll: poll, given_order: given_order)
    create(:poll_question_answer, question: question)

    question
  end

  ["application/json, text/javascript, */*; q=0.01", "application/json"].each do |accept|
    it "answers with the question's markup for the Accept header #{accept}" do
      get wizard_next_question_path(first_question), headers: { "Accept" => accept }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("question_id" => second_question.id, "has_next" => false)
      expect(response.parsed_body["html"]).to include("data-question-id=\"#{second_question.id}\"")
    end
  end
end

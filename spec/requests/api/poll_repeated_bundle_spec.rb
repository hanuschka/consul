require "swagger_helper"

describe "Sub-questions of a repeated bundle in the API", type: :request do
  let(:headers) { { "Authorization" => "Bearer #{create_api_client.access_token}" } }
  let(:poll) { create(:poll, projekt_phase: create(:projekt_phase, :voting_phase)) }
  let(:source) do
    create(:poll_question, poll: poll, title: "Which children?",
                           votation_type: VotationType.new(vote_type: :multiple, max_votes: 2))
  end
  let(:bundle) do
    create(:poll_question, :bundle, poll: poll, title: "About this child",
                                    contextualize_by_poll_question_id: source.id)
  end
  let!(:sub_question) do
    create(:poll_question, poll: poll, parent_question: bundle, title: "How is it?", given_order: 5)
  end

  before do
    create(:administrator)
    create_list(:poll_question_answer, 2, question: source)
    bundle.reload.regenerate_contexted_clones
  end

  def repeated
    Poll::Question.find(bundle.id).contexted_clones.map { |clone| yield clone.nested_questions.to_a }
  end

  def repeated_titles
    repeated { |questions| questions.map(&:title) }
  end

  it "adds, changes and removes a sub-question in every copy" do
    post "/api/polls/#{poll.id}/questions",
         params: { question: { title: "Anything else?", parent_question_id: bundle.id }},
         headers: headers, as: :json
    expect(response).to have_http_status(:created)
    expect(repeated_titles).to eq [["How is it?", "Anything else?"]] * 2

    patch "/api/poll_questions/#{sub_question.id}",
          params: { question: { title: "How is it today?" }}, headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(repeated_titles).to eq [["How is it today?", "Anything else?"]] * 2

    delete "/api/poll_questions/#{sub_question.id}", headers: headers
    expect(response).to have_http_status(:ok)
    expect(repeated_titles).to eq [["Anything else?"]] * 2
  end

  it "changes the answers of a sub-question and their order in every copy" do
    %w[yes no].each do |title|
      post "/api/poll_questions/#{sub_question.id}/answers",
           params: { answer: { title: title }}, headers: headers, as: :json
      expect(response).to have_http_status(:created)
    end

    patch "/api/poll_questions/#{sub_question.id}/answers/order",
          params: { ordered_list: sub_question.question_answers.reload.ids.reverse },
          headers: headers, as: :json

    expect(repeated { |questions| questions.sole.question_answers.map(&:title) }).to eq [%w[no yes]] * 2
  end
end

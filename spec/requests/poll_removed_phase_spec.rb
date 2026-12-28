require "rails_helper"

describe "A poll whose phase was removed", :show_exceptions, type: :request do
  let(:phase) { create(:voting_phase).tap { |record| record.projekt.update!(activated: true) } }
  let(:poll) { phase.poll }
  let!(:question) { create(:poll_question, poll: poll) }

  it "answers the step to the next question with not found" do
    get wizard_next_question_path(question)
    expect(response).to have_http_status(:ok)

    phase.hide
    get wizard_next_question_path(question)

    expect(response).to have_http_status(:not_found)
  end

  it "shows the page for a missing address when the poll itself was left behind" do
    get poll_path(poll)
    expect(response).to have_http_status(:ok)

    phase.hide
    Poll.with_hidden.find(poll.id).update_columns(hidden_at: nil)
    get poll_path(poll), headers: { "Accept" => "text/html" }

    expect(response).to have_http_status(:not_found)
    expect(Capybara.string(response.body)).to have_css("main.error-page")
  end
end

require "rails_helper"

# POST /projekt_phases/:id/create_stat_question for a Mitmachbox phase: the
# same job as for the other phase types with AI available, 403 without.
describe "Question to the data of a Mitmachbox phase", type: :request do
  let(:admin) { create(:administrator).user }
  let(:phase) { create(:mitmachbox_phase, active: true) }
  let(:path) { create_stat_question_projekt_phase_path(phase) }

  before { login_as(admin) }

  it "enqueues the question job when AI is available" do
    allow(Ai::Settings).to receive(:ai_available?).and_return(true)

    expect { post path, params: { question: "Wie war es?" }, as: :json }
      .to have_enqueued_job(AiAnalytics::StatQuestionRefresh)

    expect(response).to have_http_status(:ok)
    expect(phase.stat_questions.map { |q| [q.question, q.status] }).to eq([["Wie war es?", "pending"]])
  end

  it "answers 403 without AI and creates nothing" do
    allow(Ai::Settings).to receive(:ai_available?).and_return(false)

    expect { post path, params: { question: "Wie war es?" }, as: :json }
      .not_to have_enqueued_job(AiAnalytics::StatQuestionRefresh)

    expect(response).to have_http_status(:forbidden)
    expect(phase.stat_questions).to be_empty
  end
end

require "rails_helper"

# The question service branches a Mitmachbox phase to its own service and
# leaves the other phase types alone.
describe AiAnalytics::ProjektPhaseStatQuestion do
  it "delegates a Mitmachbox phase to Mitmachbox::EvaluationAiQuestion" do
    phase = create(:mitmachbox_phase)
    stat_question = phase.stat_questions.create!(question: "Wie war es?", status: :pending)
    service = instance_double(Mitmachbox::EvaluationAiQuestion, call: nil)
    allow(Mitmachbox::EvaluationAiQuestion).to receive(:new).with(stat_question).and_return(service)

    described_class.call(stat_question)

    expect(service).to have_received(:call)
  end

  it "keeps the no_resources path for a phase type without resources" do
    phase = create(:point_of_interest_phase)
    stat_question = phase.stat_questions.create!(question: "Wie war es?", status: :pending)
    allow(Mitmachbox::EvaluationAiQuestion).to receive(:new)

    described_class.call(stat_question)

    stat_question.reload
    expect(stat_question).to be_failed
    expect(stat_question.answer).to eq(I18n.t("custom.participation_stats.ai_question.no_resources"))
    expect(Mitmachbox::EvaluationAiQuestion).not_to have_received(:new)
  end
end

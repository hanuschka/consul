require "rails_helper"

describe AiAnalytics::StatQuestionRefresh do
  let(:stat_question) { create(:projekt_phase_stat_question) }

  before do
    allow(AiAnalytics::ProjektPhaseStatQuestion).to receive(:call)
  end

  it "delegates to the stat question service with the loaded question" do
    described_class.perform_now(stat_question.id)

    expect(AiAnalytics::ProjektPhaseStatQuestion).to have_received(:call).with(stat_question)
  end

  it "leaves the question status to the service" do
    described_class.perform_now(stat_question.id)

    expect(stat_question.reload.status).to eq "completed"
  end

  it "does not rescue errors raised by the service" do
    allow(AiAnalytics::ProjektPhaseStatQuestion).to receive(:call).and_raise(StandardError, "boom")

    expect { described_class.perform_now(stat_question.id) }.to raise_error(StandardError, "boom")

    expect(stat_question.reload.status).to eq "completed"
  end

  it "raises RecordNotFound for a question that no longer exists" do
    expect { described_class.perform_now(0) }.to raise_error(ActiveRecord::RecordNotFound)

    expect(AiAnalytics::ProjektPhaseStatQuestion).not_to have_received(:call)
  end
end

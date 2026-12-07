require "rails_helper"

describe AiAnalytics::PollStatsRefresh do
  let(:poll) { create(:poll) }

  before do
    allow(AiAnalytics::Polls::Evaluation).to receive(:call)
    allow(AiAnalytics::Polls::Report).to receive(:call)
  end

  it "runs the evaluation and the report for the poll" do
    described_class.perform_now(poll.id)

    expect(AiAnalytics::Polls::Evaluation).to have_received(:call).with(poll)
    expect(AiAnalytics::Polls::Report).to have_received(:call).with(poll)
  end

  it "marks the poll as processing while the analysis runs" do
    statuses = []
    allow(AiAnalytics::Polls::Evaluation).to receive(:call) do |evaluated_poll|
      statuses << Poll.find(evaluated_poll.id).ai_stats_refresh_status
    end

    described_class.perform_now(poll.id)

    expect(statuses).to eq ["processing"]
  end

  it "marks the poll as completed and stamps the refresh time" do
    described_class.perform_now(poll.id)

    poll.reload
    expect(poll.ai_stats_refresh_status).to eq "completed"
    expect(poll.ai_stats_refreshed_at).to be_within(1.minute).of(Time.current)
  end

  it "marks the poll as failed and re-raises when the evaluation fails" do
    allow(AiAnalytics::Polls::Evaluation).to receive(:call).and_raise(StandardError, "boom")

    expect { described_class.perform_now(poll.id) }.to raise_error(StandardError, "boom")

    poll.reload
    expect(poll.ai_stats_refresh_status).to eq "failed"
    expect(poll.ai_stats_refreshed_at).to be_nil
    expect(AiAnalytics::Polls::Report).not_to have_received(:call)
  end

  it "marks the poll as failed and re-raises when the report fails" do
    allow(AiAnalytics::Polls::Report).to receive(:call).and_raise(StandardError, "report boom")

    expect { described_class.perform_now(poll.id) }.to raise_error(StandardError, "report boom")

    expect(poll.reload.ai_stats_refresh_status).to eq "failed"
  end

  it "raises RecordNotFound for a poll that no longer exists" do
    expect { described_class.perform_now(0) }.to raise_error(ActiveRecord::RecordNotFound)

    expect(AiAnalytics::Polls::Evaluation).not_to have_received(:call)
  end
end

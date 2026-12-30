require "rails_helper"

describe AiAnalytics::GenerateAllStats do
  let(:phase) { create(:proposal_phase, ai_stats: { "topic_clustering" => previous }) }
  let(:previous) { [{ "name" => "Bisher", "subtopics" => [{ "name" => "Alt", "resource_ids" => [1] }] }] }
  let(:topics) { [{ "name" => "Neu", "subtopics" => [{ "name" => "Neu", "resource_ids" => [2] }] }] }
  let(:summary) { { summary: "Kurz.", tone_of_participation: "sachlich ruhig", tone_of_comments: nil } }
  let(:stats) { described_class.call(phase) }

  before do
    create(:proposal, projekt_phase: phase, description: "<p>#{"a" * 400}</p>")
    allow(AiAnalytics::ProjektPhaseSummary).to receive(:call).and_return(summary)
    allow(AiAnalytics::TopicClustering).to receive(:call).and_return(topics)
    allow(AiAnalytics::SemanticClustering).to receive(:call).and_return(topics)
  end

  it "stores no notes when nothing failed and no text was shortened" do
    expect(stats).to include(summary: "Kurz.", topic_clustering: topics, semantic_clustering: topics)
    expect(stats).not_to have_key(:analysis_notes)
  end

  it "keeps the previous topics and says so when the grouping fails" do
    allow(AiAnalytics::TopicClustering).to receive(:call).and_return(nil)

    expect(stats[:topic_clustering]).to eq(previous)
    expect(stats[:semantic_clustering]).to eq(topics)
    expect(stats[:analysis_notes]).to eq(failed: ["topic_clustering"])
  end

  it "stores an empty list when a first grouping fails" do
    allow(AiAnalytics::SemanticClustering).to receive(:call).and_return(nil)

    expect(stats[:semantic_clustering]).to eq([])
    expect(stats[:analysis_notes]).to eq(failed: ["semantic_clustering"])
  end

  it "notes how many contributions and comments were shortened" do
    stub_const("AiAnalytics::ContributionTexts::MAX_TOTAL", 100)
    summary[:shortened_comments] = { count: 3, limit: 50 }

    expect(stats[:analysis_notes]).to eq(
      shortened: { count: 1, limit: 100 }, shortened_comments: { count: 3, limit: 50 }
    )
  end
end

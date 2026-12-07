require "rails_helper"

describe ProjektPhaseStats::FullStatsCollector do
  let(:phase) { create(:proposal_phase, active: true) }

  before do
    proposal = create(:proposal, projekt_phase: phase)
    create(:comment, commentable: proposal)
  end

  it "collects every section for a proposal phase" do
    stats = described_class.call(phase)

    expect(stats.keys).to contain_exactly(:label_sentiment, :timeline, :user_segments, :heatmap, :participations)
    expect(stats[:timeline]).to include(total_submissions: 1, total_comments: 1)
    expect(stats[:timeline][:submissions][:values]).to eq [1]
    expect(stats[:label_sentiment].keys).to include(:labels, :sentiments)
    expect(stats[:user_segments].keys).to include(:gender, :age, :geozone, :individual_groups)
    expect(stats[:heatmap].keys).to contain_exactly(:coordinates, :map_center, :map_zoom)
  end

  it "returns nil for a section that fails and keeps the others" do
    allow(ProjektPhaseStats::TimelineQuery).to receive(:call).and_raise(StandardError, "boom")

    stats = described_class.call(phase)

    expect(stats[:timeline]).to be_nil
    expect(stats[:heatmap]).to be_present
  end

  it "has no participations list for a comment phase" do
    expect(described_class.call(create(:comment_phase, active: true))[:participations]).to eq []
  end

  it "returns nothing for a phase type without full stats" do
    expect(described_class.call(create(:voting_phase, active: true))).to eq({})
  end
end

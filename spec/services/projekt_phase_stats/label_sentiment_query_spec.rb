require "rails_helper"

describe ProjektPhaseStats::LabelSentimentQuery do
  it "counts only proposals a visitor can see" do
    phase = create(:proposal_phase, active: true)
    sentiment = Sentiment.create!(projekt_phase: phase, name: "Positive", color: "#2e7d32")
    create(:proposal, projekt_phase: phase, sentiment: sentiment)
    create(:proposal, projekt_phase: phase, sentiment: sentiment, admin_accepted: false)

    expect(described_class.new(phase).sentiments_data[:values]).to eq([1])
  end
end

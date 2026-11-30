require "rails_helper"

# The per-phase switch for the AI analysis of free texts. It is off by default
# and only counts where the instance has an AI at all.
describe ProjektPhase::MitmachboxPhase, "#ai_open_answers?" do
  let(:phase) { create(:mitmachbox_phase) }
  let(:key) { "feature.mitmachbox.ai_open_answers" }

  before { allow(Ai::Settings).to receive(:ai_available?).and_return(true) }

  it "is false by default" do
    expect(phase.settings.find_by(key: key).value).to be_blank
    expect(phase.ai_open_answers?).to be false
  end

  it "is true when the setting is active and AI is available" do
    phase.settings.find_by(key: key).update!(value: "active")

    expect(phase.reload.ai_open_answers?).to be true
  end

  it "is false when the setting is active and AI is not available" do
    phase.settings.find_by(key: key).update!(value: "active")
    allow(Ai::Settings).to receive(:ai_available?).and_return(false)

    expect(phase.reload.ai_open_answers?).to be false
  end

  it "is false for a phase without the setting row" do
    phase.settings.where(key: key).delete_all

    expect(phase.reload.ai_open_answers?).to be false
  end
end

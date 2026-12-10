require "rails_helper"

# The hourly refresh also keeps the stored stats of Mitmachbox phases current
# while the phase runs and for a while after its end (boxes upload late).
describe ProjektPhase::StatsRefreshService do
  let(:projekt) { create(:projekt) }
  let(:end_date) { Time.zone.today }
  let(:survey_id) { "7" }
  let!(:phase) do
    create(:mitmachbox_phase, projekt: projekt, active: true, end_date: end_date, mitmachbox_survey_id: survey_id)
  end
  let(:evaluation) { projekt.create_projekt_evaluation!(status: :completed) }
  let(:generated_at) { 51.minutes.ago }
  let(:row_status) { :completed }
  let!(:row) do
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: row_status, generated_at: generated_at,
      data: { "phase_type" => "ProjektPhase::MitmachboxPhase", "stats" => { "responses_total" => 1 } }
    )
  end

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(ProjektEvaluations::GeneratePhaseEvaluation).to receive(:refresh_regular_stats)
  end

  def expect_refresh
    described_class.new.call

    expect(ProjektEvaluations::GeneratePhaseEvaluation).to have_received(:refresh_regular_stats).with(row)
  end

  def expect_no_refresh
    described_class.new.call

    expect(ProjektEvaluations::GeneratePhaseEvaluation).not_to have_received(:refresh_regular_stats)
  end

  it "defines the window after the end of the phase" do
    expect(described_class::MITMACHBOX_REFRESH_DAYS_AFTER_END).to eq(14)
  end

  it "refreshes a row generated 51 minutes ago for a phase that ends today" do
    expect_refresh
  end

  context "when the row was generated 10 minutes ago" do
    let(:generated_at) { 10.minutes.ago }

    it "does not refresh" do
      expect_no_refresh
    end
  end

  context "when the row has no generation time" do
    let(:generated_at) { nil }

    it "refreshes" do
      expect_refresh
    end
  end

  context "when the phase ended 15 days ago" do
    let(:end_date) { 15.days.ago.to_date }

    it "does not refresh" do
      expect_no_refresh
    end
  end

  context "when the phase ended 14 days ago" do
    let(:end_date) { 14.days.ago.to_date }

    it "still refreshes" do
      expect_refresh
    end
  end

  context "when the phase has no end date" do
    let(:end_date) { nil }

    it "refreshes" do
      expect_refresh
    end
  end

  context "when the row is not completed" do
    let(:row_status) { :failed }

    it "does not refresh" do
      expect_no_refresh
    end
  end

  context "when the row is still processing" do
    let(:row_status) { :processing }

    it "does not refresh" do
      expect_no_refresh
    end
  end

  context "when the phase is not active" do
    before { phase.update_column(:active, false) }

    it "does not refresh" do
      expect_no_refresh
    end
  end

  context "when the phase is not linked to a survey" do
    let(:survey_id) { nil }

    it "does not refresh" do
      expect_no_refresh
    end
  end

  context "when the platform is not configured" do
    before { allow(Mitmachbox).to receive(:configured?).and_return(false) }

    it "does not refresh, so the stored stats are not overwritten" do
      expect_no_refresh
    end
  end

  context "when the phase has no evaluation row" do
    let!(:row) { nil }

    it "does nothing" do
      expect { described_class.new.call }.not_to raise_error
      expect(ProjektEvaluations::GeneratePhaseEvaluation).not_to have_received(:refresh_regular_stats)
    end
  end
end

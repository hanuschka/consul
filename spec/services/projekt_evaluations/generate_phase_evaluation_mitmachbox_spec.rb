require "rails_helper"
require "mitmachbox/error"

# A Mitmachbox phase gets stored stats and no AI: not in its own row, not in
# the project summary.
describe ProjektEvaluations::GeneratePhaseEvaluation do
  let(:projekt) { create(:projekt) }
  let!(:phase) { create(:mitmachbox_phase, projekt: projekt, active: true) }
  let(:evaluation) { projekt.create_projekt_evaluation!(status: :pending) }
  let(:row) { evaluation.projekt_phase_evaluations.create!(projekt_phase: phase, status: :pending) }
  let(:stats) do
    { linked: true, published: true, survey_id: 7, responses_total: 40, responses_device: 30, responses_web: 10,
      places_count: 2, days_count: 3, languages_count: 2, open_text_count: 7 }
  end

  before do
    allow(Mitmachbox::EvaluationStats).to receive(:call).and_return(stats)
    allow(Ai::Settings).to receive(:ai_available?).and_return(true)
    allow(ProjektEvaluations::GeneratePhaseKeyFindings).to receive(:call).and_return(["x"])
    allow(ProjektEvaluations::GeneratePhaseShortSummary).to receive(:call).and_return("x")
    allow(ProjektEvaluations::GenerateProposalPhaseSummary).to receive(:call).and_return("x")
    allow(ProjektEvaluations::GenerateVotingPhaseSummary).to receive(:call).and_return("x")
    allow(AiAnalytics::ProjektPhaseStatsRefresh).to receive(:perform_now)
  end

  describe ".call" do
    it "completes the row with the stats" do
      described_class.call(row)

      row.reload
      expect(row).to be_completed
      expect(row.generated_at).to be_present
      expect(row.data["phase_type"]).to eq("ProjektPhase::MitmachboxPhase")
      expect(row.data["stats"]["responses_total"]).to eq(40)
      expect(row.data["stats"]["open_text_count"]).to eq(7)
    end

    it "builds no AI keys even when the AI is available" do
      described_class.call(row)

      expect(ProjektEvaluations::GeneratePhaseKeyFindings).not_to have_received(:call)
      expect(ProjektEvaluations::GeneratePhaseShortSummary).not_to have_received(:call)
      expect(AiAnalytics::ProjektPhaseStatsRefresh).not_to have_received(:perform_now)
      expect(row.reload.data.keys).not_to include(*ProjektEvaluations::GeneratePhaseEvaluation::AI_DATA_KEYS.map(&:to_s))
    end

    it "keeps the AI keys the row already carries" do
      row.update!(data: { "short_summary" => "Alt" })

      described_class.call(row)

      expect(row.reload.data["short_summary"]).to eq("Alt")
    end

    it "stores a phase without a survey as unlinked" do
      allow(Mitmachbox::EvaluationStats).to receive(:call).and_return(linked: false, responses_total: 0)

      described_class.call(row)

      expect(row.reload).to be_completed
      expect(row.data["stats"]).to eq("linked" => false, "responses_total" => 0)
    end

    it "marks the row failed and raises when the platform fails" do
      allow(Mitmachbox::EvaluationStats).to receive(:call).and_raise(Mitmachbox::ConnectionError.new("down"))

      expect { described_class.call(row) }.to raise_error(Mitmachbox::ConnectionError)
      expect(row.reload).to be_failed
    end
  end

  describe ".regenerate_ai_stats" do
    it "leaves the data unchanged" do
      described_class.call(row)
      before_data = row.reload.data.deep_dup

      described_class.regenerate_ai_stats(row)

      expect(row.reload.data).to eq(before_data)
      expect(row).to be_completed
      expect(ProjektEvaluations::GeneratePhaseKeyFindings).not_to have_received(:call)
    end

    it "gives a stuck processing row with data back its completed state" do
      row.update!(status: :processing, data: { "stats" => { "responses_total" => 1 } })

      described_class.regenerate_ai_stats(row)

      expect(row.reload).to be_completed
      expect(row.data["stats"]["responses_total"]).to eq(1)
    end

    it "gives a stuck processing row without data back its pending state" do
      row.update!(status: :processing, data: nil)

      described_class.regenerate_ai_stats(row)

      expect(row.reload).to be_pending
    end
  end

  describe ".refresh_regular_stats" do
    it "replaces the stats and keeps the rest" do
      row.update!(status: :completed, data: { "short_summary" => "Alt", "stats" => { "responses_total" => 1 } })

      described_class.refresh_regular_stats(row)

      row.reload
      expect(row.data["stats"]["responses_total"]).to eq(40)
      expect(row.data["short_summary"]).to eq("Alt")
    end

    it "logs a platform error by its class only" do
      row.update!(status: :completed, data: { "stats" => { "responses_total" => 1 } })
      allow(Mitmachbox::EvaluationStats).to receive(:call)
        .and_raise(Mitmachbox::ApiError.new(api_message: "Max Mustermann"))
      allow(Rails.logger).to receive(:error)

      described_class.refresh_regular_stats(row)

      expect(Rails.logger).to have_received(:error).with(include("Mitmachbox::ApiError")).once
      expect(Rails.logger).not_to have_received(:error).with(include("Max Mustermann"))
    end

    it "keeps the old data when the platform fails" do
      row.update!(status: :completed, data: { "stats" => { "responses_total" => 1 } })
      allow(Mitmachbox::EvaluationStats).to receive(:call).and_raise(Mitmachbox::ConnectionError.new("down"))

      expect(described_class.refresh_regular_stats(row)).to be_nil
      expect(row.reload.data["stats"]["responses_total"]).to eq(1)
      expect(row).to be_completed
    end
  end

  describe "the project AI summary" do
    let!(:proposal_phase) { create(:proposal_phase, projekt: projekt, active: true) }

    before do
      allow(ProjektEvaluations::GenerateAiProjectSummary).to receive(:call).and_return("Zusammenfassung")
      allow(ProjektEvaluations::GenerateProjectContentSummary).to receive(:call).and_return("Inhalt")
    end

    it "is built without the Mitmachbox phase" do
      ProjektEvaluations::GenerateEvaluation.call(projekt)

      expect(ProjektEvaluations::GenerateAiProjectSummary).to have_received(:call) do |_projekt, summary_stats|
        types = summary_stats[:phases].map { |entry| entry[:phase_type] }

        expect(types).to eq(["ProjektPhase::ProposalPhase"])
        expect(summary_stats[:phases].to_json).not_to include("responses_total")
      end
    end

    it "is built with the totals of the other phases only" do
      ProjektEvaluations::GenerateEvaluation.call(projekt)

      expect(ProjektEvaluations::GenerateAiProjectSummary).to have_received(:call) do |_projekt, summary_stats|
        expect(summary_stats[:totals]).to eq(
          total_participants: 0, total_contributions: 0, total_supports: 0, phases_count: 1
        )
      end
    end

    context "when the platform fails during the project evaluation" do
      let(:stored_stats) { stats.stringify_keys }

      before do
        evaluation.projekt_phase_evaluations.create!(
          projekt_phase: phase, status: :completed, generated_at: 2.hours.ago,
          data: { "phase_type" => "ProjektPhase::MitmachboxPhase", "stats" => stored_stats }
        )
        allow(Mitmachbox::EvaluationStats).to receive(:call).and_raise(Mitmachbox::ConnectionError.new("down"))
      end

      it "completes and takes the Mitmachbox totals from the stored row" do
        result = ProjektEvaluations::GenerateEvaluation.call(projekt)

        expect(result).to be_completed
        expect(result.data["totals"]).to include("total_participants" => 40, "total_contributions" => 7,
                                                  "phases_count" => 2)
        expect(phase.reload.projekt_phase_evaluation).to be_failed
        expect(phase.projekt_phase_evaluation.data["stats"]["responses_total"]).to eq(40)
      end

      it "calls the platform only for the phase rows, not for the project totals" do
        ProjektEvaluations::GenerateEvaluation.call(projekt)

        expect(Mitmachbox::EvaluationStats).to have_received(:call).once
      end

      it "counts a phase without a stored row as empty" do
        phase.projekt_phase_evaluation.destroy

        totals = ProjektEvaluations::AggregateStatistics.call(projekt.reload)[:totals]

        expect(totals[:total_participants]).to eq(0)
        expect(Mitmachbox::EvaluationStats).not_to have_received(:call)
      end

      it "keeps the live read raising for a single phase" do
        expect { ProjektEvaluations::AggregateStatistics.new(projekt).call_for_phase(phase) }
          .to raise_error(Mitmachbox::ConnectionError)
      end
    end

    describe "logging" do
      let(:platform_error) { Mitmachbox::ApiError.new(api_message: "Max Mustermann") }

      before do
        allow(Rails.logger).to receive(:error)
        allow(Rails.logger).to receive(:warn)
      end

      it "logs a platform error of the whole generation by its class only" do
        allow(ProjektEvaluations::AggregateStatistics).to receive(:call).and_raise(platform_error)

        expect { ProjektEvaluations::GenerateEvaluation.call(projekt) }.to raise_error(Mitmachbox::ApiError)

        expect(Rails.logger).to have_received(:error).with(include("Mitmachbox::ApiError"))
        expect(Rails.logger).not_to have_received(:error).with(include("Max Mustermann"))
      end

      it "logs a platform error of a generated part by its class only" do
        allow(ProjektEvaluations::GenerateAiProjectSummary).to receive(:call).and_raise(platform_error)

        ProjektEvaluations::GenerateEvaluation.call(projekt)

        expect(Rails.logger).to have_received(:warn).with(include("Mitmachbox::ApiError"))
        expect(Rails.logger).not_to have_received(:warn).with(include("Max Mustermann"))
      end

      it "logs a platform error of a phase row by its class only" do
        allow(ProjektEvaluations::GeneratePhaseEvaluation).to receive(:call).and_raise(platform_error)

        ProjektEvaluations::GenerateEvaluation.call(projekt)

        expect(Rails.logger).to have_received(:warn).with(include("Mitmachbox::ApiError")).at_least(:once)
        expect(Rails.logger).not_to have_received(:warn).with(include("Max Mustermann"))
      end
    end

    it "still stores the Mitmachbox phase and its totals in the evaluation" do
      evaluation = ProjektEvaluations::GenerateEvaluation.call(projekt)

      mitmachbox_row = evaluation.projekt_phase_evaluations.find_by(projekt_phase: phase)
      expect(mitmachbox_row).to be_completed
      expect(mitmachbox_row.data["stats"]["responses_total"]).to eq(40)
      expect(evaluation.data["totals"]["total_participants"]).to eq(40)
    end
  end
end

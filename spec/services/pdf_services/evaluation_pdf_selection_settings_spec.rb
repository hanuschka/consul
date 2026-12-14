require "rails_helper"

describe PdfServices::EvaluationPdfSelection do
  describe ".all" do
    it "reads the switches of all Mitmachbox phases of the evaluation with one query" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)
      projekt = create(:projekt)
      evaluation = projekt.create_projekt_evaluation!(status: :completed, generated_at: Time.current)
      create_list(:mitmachbox_phase, 3, projekt: projekt).each do |phase|
        evaluation.projekt_phase_evaluations.create!(
          projekt_phase: phase, status: :completed, generated_at: Time.current,
          data: { "phase_id" => phase.id, "phase_type" => "ProjektPhase::MitmachboxPhase", "stats" => {} }
        )
      end
      table = ProjektPhaseSetting.table_name
      queries = []
      count = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?(table) }

      ActiveSupport::Notifications.subscribed(count, "sql.active_record") do
        described_class.all(ProjektEvaluation.find(evaluation.id))
      end

      expect(queries.size).to eq 1
    end
  end
end

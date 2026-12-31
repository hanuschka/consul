require "rails_helper"

describe Projekts::CrossInstanceImport::ImportService do
  let(:source) { create(:projekt, name: "Radweg Nord") }
  let(:importer) { create(:administrator).user }
  let(:target) { create(:projekt, author: importer) }

  def import
    bundle = JSON.parse(Projekts::SerializeForExport.call(source: source).to_json)
    described_class.call(bundle: bundle, target: target)
  end

  it "brings the questions of a question phase and the texts of a legislation phase along" do
    question_phase = create(:projekt_phase, projekt: source, type: "ProjektPhase::QuestionPhase")
    question = ProjektQuestion.create!(projekt_phase: question_phase, title: "What is missing?",
                                       author: create(:user))
    question.question_options.create!(value: "Benches")
    legislation_phase = ProjektPhase::LegislationPhase.create!(projekt: source).reload
    legislation_phase.legislation_process.draft_versions.create!(title: "Statute", body: "Paragraph 1",
                                                                 status: "published")

    result = import

    expect(result).to be_success
    copied_question = ProjektQuestion.find_by!(projekt_phase_id: target.projekt_phases.ids)
    expect(copied_question).to have_attributes(title: "What is missing?", author: importer)
    expect(copied_question.question_options.map(&:value)).to eq ["Benches"]
    copied_process = Legislation::Process.find_by!(projekt_phase_id: target.projekt_phases.ids)
    expect(copied_process.draft_versions.map(&:body)).to eq ["Paragraph 1"]
  end
end

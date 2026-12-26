require "rails_helper"

describe ProjektImports::ExecuteImportJob do
  let(:admin) { create(:administrator).user }
  let(:projekt_import) { template_import(user: admin) }

  def run
    ProjektImports::ExecuteImportJob.perform_now(projekt_import.id)
    projekt_import.reload
  end

  it "builds the projekt from the draft, hidden and with the changes made to it" do
    editor = ProjektTemplates::DraftEditor.new(projekt_import: projekt_import)
    editor.remove(["map"])
    editor.update_texts("survey.name" => "Wie heizen Sie?")

    run

    projekt = projekt_import.projekt
    expect(projekt_import).to be_completed
    expect(projekt).not_to be_activated
    expect(projekt.author).to eq admin
    expect(projekt.name).to include "Musterstadt"
    expect(projekt.projekt_phases.map(&:phase_tab_name)).to include "Wie heizen Sie?"
    expect(projekt.projekt_phases.map(&:type)).not_to include "ProjektPhase::MapPhase"
  end

  it "tells the admin which places are still open" do
    run

    expect(projekt_import.warnings.pluck("message").join).to include "Planungsbüro"
  end

  it "says nothing when every place has been filled in" do
    names = projekt_import.template_draft.open_placeholders
    ProjektTemplates::DraftEditor.new(projekt_import: projekt_import)
      .update_details(placeholders: names.index_with("Ausgefüllt"))

    run

    expect(projekt_import.warnings).to eq []
  end

  it "keeps the draft when the copy fails, so that it can be tried again" do
    allow(Projekts::CrossInstanceImport::ImportService)
      .to receive(:call).and_return(ServiceResult.failure(error: "kaputt"))

    run

    expect(projekt_import).to be_failed
    expect(projekt_import).to be_retryable
    expect(projekt_import.error_details["message"]).to eq "kaputt"

    projekt_import.reset_for_retry!
    ProjektImports::DispatchSourceJob.call(projekt_import: projekt_import)

    expect(projekt_import.reload).to be_chatting
  end
end

require "rails_helper"

describe "Copying a project whose phase offers drafts", :saved_drafts do
  SavedDraftsHelpers::KINDS.each do |name, kind|
    it "takes over whether #{name} can be saved as a draft, but no drafts" do
      source_phase = draft_phase_for(kind)
      saved_draft(source_phase)
      copy = create(:projekt)

      expect(Projekts::CopyService.call(source: source_phase.projekt, copy: copy)).to be_success

      copied_phase = copy.reload.projekt_phases.find_by(type: source_phase.type)
      expect(copied_phase.settings.find_by(key: "feature.form.allow_drafts").value).to eq "active"
      expect(Proposal.saved_drafts.count + Budget::Investment.saved_drafts.count).to eq 1
    end
  end
end

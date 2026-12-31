require "rails_helper"

describe SavableAsDraft, :saved_drafts do
  SavedDraftsHelpers::KINDS.each do |name, kind|
    describe "of #{name}" do
      let(:phase) { draft_phase_for(kind, ends_on: Date.new(2027, 5, 16)) }
      let(:draft) { saved_draft(phase) }

      def at(time)
        travel_back
        travel_to(time)
        yield draft.class.saved_drafts.find(draft.id)
      end

      before do
        travel_to(Time.zone.local(2027, 5, 1, 12))
        draft
      end

      after { travel_back }

      it "stays out of everything that lists contributions" do
        expect(draft.class.all).to be_empty
        expect(phase.reload.resource_count).to eq 0
        expect(draft.author.public_send(kind == :proposal ? :proposals : :budget_investments)).to be_empty
      end

      it "leaves no trace in the change history" do
        expect { draft.save_as_draft }.not_to change(Audited::Audit, :count)
      end

      it "can be handed in until the end of the last day" do
        at(Time.zone.local(2027, 5, 16, 23, 0)) { |record| expect(record).to be_draft_submittable }
        at(Time.zone.local(2027, 5, 17, 0, 1)) { |record| expect(record).not_to be_draft_submittable }
      end

      it "is kept for thirty days after that" do
        expect(draft.draft_kept_until).to eq Date.new(2027, 6, 15)
        at(Time.zone.local(2027, 6, 15, 12)) { |record| expect(record).not_to be_draft_expired }
        at(Time.zone.local(2027, 6, 16, 0, 1)) { |record| expect(record).to be_draft_expired }
      end

      it "has no end where the phase has none" do
        end_submissions(phase, on: nil)
        record = draft.class.saved_drafts.find(draft.id)

        expect(record).not_to be_draft_expired
        expect(record.draft_kept_until).to be_nil
        expect(record).not_to be_draft_reminder_due
      end

      it "goes with the account of its author" do
        draft.author.erase

        expect(draft.class.unscoped.where(id: draft.id)).to be_empty
      end

      it "is not taken for a leftover of the similarity check" do
        draft.update_columns(created_at: 3.days.ago, similar_contributions_check_status: "completed")

        SimilarContributions::PruneAbandonedDraftsJob.perform_now

        expect(draft.class.saved_drafts).to include draft
      end
    end
  end
end

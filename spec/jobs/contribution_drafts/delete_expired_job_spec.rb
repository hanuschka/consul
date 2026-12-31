require "rails_helper"

describe ContributionDrafts::DeleteExpiredJob, :saved_drafts do
  SavedDraftsHelpers::KINDS.each do |name, kind|
    describe "for the draft of #{name}" do
      let(:phase) { draft_phase_for(kind) }
      let!(:draft) { saved_draft(phase) }

      def kept?
        draft.class.unscoped.exists?(draft.id)
      end

      it "deletes it once the end of the phase is thirty days ago" do
        end_submissions(phase, on: 30.days.ago.to_date)
        ContributionDrafts::DeleteExpiredJob.perform_now
        expect(kept?).to be true

        end_submissions(phase, on: 31.days.ago.to_date)
        ContributionDrafts::DeleteExpiredJob.perform_now
        expect(kept?).to be false
      end

      it "deletes it in a phase that was hidden, too" do
        end_submissions(phase, on: 31.days.ago.to_date)
        phase.update_columns(hidden_at: Time.current)

        ContributionDrafts::DeleteExpiredJob.perform_now

        expect(kept?).to be false
      end

      it "leaves what was handed in" do
        UserResources::PublishService.call(draft)
        end_submissions(phase, on: 60.days.ago.to_date)

        ContributionDrafts::DeleteExpiredJob.perform_now

        expect(kept?).to be true
      end
    end
  end

  it "goes on when one draft cannot be deleted" do
    phase = draft_phase_for(:proposal)
    drafts = Array.new(2) { saved_draft(phase) }
    end_submissions(phase, on: 60.days.ago.to_date)
    stuck = drafts.first.id
    allow_any_instance_of(Proposal).to receive(:delete_saved_draft!).and_wrap_original do |original|
      raise ActiveRecord::RecordNotDestroyed if original.receiver.id == stuck

      original.call
    end

    ContributionDrafts::DeleteExpiredJob.perform_now

    expect(Proposal.saved_drafts.ids).to eq [stuck]
  end
end

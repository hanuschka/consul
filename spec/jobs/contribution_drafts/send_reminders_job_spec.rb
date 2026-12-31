require "rails_helper"

describe ContributionDrafts::SendRemindersJob, :saved_drafts do
  include ActiveJob::TestHelper

  SavedDraftsHelpers::KINDS.each do |name, kind|
    describe "for the draft of #{name}" do
      let(:phase) { draft_phase_for(kind, ends_on: Date.new(2027, 5, 16)) }
      let!(:draft) { travel_to(Time.zone.local(2027, 5, 1, 12)) { saved_draft(phase) } }

      def run_on(day)
        travel_to(Time.zone.local(2027, 5, day, 8)) { described_class.perform_now }
      end

      it "sends draft_reminder three days before the end, and only once" do
        expect { run_on(12) }.not_to have_enqueued_mail(Mailer, :draft_reminder)
        expect { run_on(13) }.to have_enqueued_mail(Mailer, :draft_reminder).with(draft).once
        expect { run_on(14) }.not_to have_enqueued_mail(Mailer, :draft_reminder)
      end

      it "makes up for a run that was missed" do
        expect { run_on(15) }.to have_enqueued_mail(Mailer, :draft_reminder).once
      end

      it "sends no draft_reminder after the end" do
        expect { run_on(17) }.not_to have_enqueued_mail(Mailer, :draft_reminder)
      end

      it "sends no draft_reminder for a draft that was handed in or deleted" do
        travel_to(Time.zone.local(2027, 5, 2, 12)) { UserResources::PublishService.call(draft) }
        travel_to(Time.zone.local(2027, 5, 2, 12)) { saved_draft(phase).delete_saved_draft! }

        expect { run_on(13) }.not_to have_enqueued_mail(Mailer, :draft_reminder)
      end

      it "sends no draft_reminder for a draft that cannot be handed in" do
        phase.update_columns(active: false)

        expect { run_on(13) }.not_to have_enqueued_mail(Mailer, :draft_reminder)
      end

      it "leaves out the drafts the checks park in the background" do
        draft.update_columns(saved_as_draft_at: nil)

        expect { run_on(13) }.not_to have_enqueued_mail(Mailer, :draft_reminder)
      end
    end
  end
end

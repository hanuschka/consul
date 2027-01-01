require "rails_helper"

describe "contribution_drafts tasks", :saved_drafts do
  include ActiveJob::TestHelper

  before { Rake::Task[self.class.metadata[:description]].reenable }

  describe "contribution_drafts:send_reminders" do
    it "sends draft_reminder for a draft whose time runs out" do
      saved_draft(draft_phase_for(:proposal, ends_on: 2.days.from_now.to_date))

      expect { Rake::Task["contribution_drafts:send_reminders"].invoke }
        .to have_enqueued_mail(Mailer, :draft_reminder).once
    end
  end
end

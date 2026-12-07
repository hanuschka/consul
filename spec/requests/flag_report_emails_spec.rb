require "rails_helper"

# The report the moderation team gets when a citizen flags a contribution or a comment
# as inappropriate (ModerationMailer#flag_report, sent by Flags::NotifyModerationJob).
describe "Email to the moderation team about a flagged contribution", type: :request do
  include ActiveJob::TestHelper

  let(:reporter) { create(:user) }
  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now)
  end
  let(:proposal) { create(:proposal, projekt_phase: projekt_phase) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    Setting["moderation.reports_notification_email"] = "moderation@consul.dev"
    login_as(reporter)
  end

  def flag_report_recipients
    ActionMailer::Base.deliveries.select { |mail| mail.to == ["moderation@consul.dev"] }
  end

  describe "a citizen flags a proposal" do
    it "queues the report and mails it to the configured address" do
      expect { put flag_proposal_path(proposal) }.to have_enqueued_job(Flags::NotifyModerationJob)

      expect(response).to redirect_to(proposal_path(proposal))
      expect(Flag.flagged?(reporter, proposal)).to be true

      perform_enqueued_jobs(only: Flags::NotifyModerationJob)
      expect(flag_report_recipients.size).to eq 1
      expect(flag_report_recipients.first.subject)
        .to eq I18n.t("custom.moderation_mailer.flag_report.subject")
    end

    it "does not send a second flag_report when the same citizen flags it again" do
      put flag_proposal_path(proposal)

      expect { put flag_proposal_path(proposal) }.not_to have_enqueued_job(Flags::NotifyModerationJob)

      expect(response).to redirect_to(proposal_path(proposal))
      expect(Flag.where(user: reporter, flaggable: proposal).count).to eq 1
    end

    it "sends no flag_report when no address is configured" do
      Setting["moderation.reports_notification_email"] = ""

      perform_enqueued_jobs(only: Flags::NotifyModerationJob) { put flag_proposal_path(proposal) }

      expect(Flag.flagged?(reporter, proposal)).to be true
      expect(ActionMailer::Base.deliveries).to be_empty
    end
  end

  describe "a citizen flags a comment" do
    let(:comment) { create(:comment, commentable: proposal) }

    it "queues the report and mails it to the configured address" do
      expect { put flag_comment_path(comment), xhr: true }.to have_enqueued_job(Flags::NotifyModerationJob)

      expect(Flag.flagged?(reporter, comment)).to be true

      perform_enqueued_jobs(only: Flags::NotifyModerationJob)
      expect(flag_report_recipients.size).to eq 1
    end

    it "does not send a second flag_report when the same citizen flags it again" do
      put flag_comment_path(comment), xhr: true

      expect { put flag_comment_path(comment), xhr: true }
        .not_to have_enqueued_job(Flags::NotifyModerationJob)

      expect(Flag.where(user: reporter, flaggable: comment).count).to eq 1
    end
  end

  describe "a citizen flags a proposal of a participatory budget" do
    let(:budget) { create(:budget, :with_heading, :accepting_now) }
    let(:investment) { create(:budget_investment, heading: budget.heading) }

    it "queues the report and mails it to the configured address" do
      expect { put flag_budget_investment_path(budget, investment) }
        .to have_enqueued_job(Flags::NotifyModerationJob)

      expect(response).to redirect_to(budget_investment_path(budget, investment))
      expect(Flag.flagged?(reporter, investment)).to be true

      perform_enqueued_jobs(only: Flags::NotifyModerationJob)
      expect(flag_report_recipients.size).to eq 1
    end

    it "does not send a second flag_report when the same citizen flags it again" do
      put flag_budget_investment_path(budget, investment)

      expect { put flag_budget_investment_path(budget, investment) }
        .not_to have_enqueued_job(Flags::NotifyModerationJob)

      expect(Flag.where(user: reporter, flaggable: investment).count).to eq 1
    end
  end
end

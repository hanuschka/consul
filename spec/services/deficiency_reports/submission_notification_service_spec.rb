require "rails_helper"

describe DeficiencyReports::SubmissionNotificationService do
  include ActiveJob::TestHelper

  let(:author) { create(:user) }
  let(:officer) { create(:deficiency_report_officer) }
  let(:report) { create(:deficiency_report, author: author, responsible: officer) }

  def submit(deficiency_report = report)
    described_class.call(deficiency_report)
  end

  def group_with(*officers, default_email: nil)
    group = create(:deficiency_report_officer_group, default_email: default_email)
    officers.each do |member|
      create(:deficiency_report_officer_group_assignment, officer: member, officer_group: group)
    end
    group
  end

  describe "the reporter" do
    it "gets a confirmation of the submission" do
      expect { submit }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_submission).with(report)
    end

    it "gets a confirmation when someone else recorded the report for them" do
      report.update_column(:recorded_by_id, create(:user).id)

      expect { submit }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_submission).with(report)
    end

    it "gets nothing when the report was recorded under their own account" do
      report.update_column(:recorded_by_id, author.id)

      expect { submit }.not_to have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_submission)
    end

    it "gets nothing without an email address" do
      report
      author.update_column(:email, "")

      expect { submit(report.reload) }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_submission)
    end
  end

  describe "an officer who is responsible in person" do
    it "gets the officer mail" do
      expect { submit }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_officer).with(report, officer)
    end

    it "gets a notification and an email activity" do
      submit

      expect(Notification.where(user: officer.user, notifiable: report)).to exist
      expect(Activity.where(user: officer.user, action: "email", actionable: report)).to exist
    end
  end

  describe "a report nobody is responsible for" do
    it "mails no officer" do
      report.update_columns(responsible_type: nil, responsible_id: nil)

      expect { submit(report.reload) }.not_to have_enqueued_mail(DeficiencyReportMailer, :notify_officer)
    end
  end

  describe "an officer group without a default email" do
    let(:colleague) { create(:deficiency_report_officer) }
    let(:report) { create(:deficiency_report, author: author, responsible: group_with(officer, colleague)) }

    it "mails every officer of the group" do
      expect { submit }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_officer).with(report, officer)
        .and have_enqueued_mail(DeficiencyReportMailer, :notify_officer).with(report, colleague)
    end

    it "sends no group mail" do
      expect { submit }.not_to have_enqueued_mail(DeficiencyReportMailer, :notify_default_officer_group_email)
    end
  end

  describe "an officer group with a default email" do
    let(:report) do
      create(:deficiency_report, author: author,
                                 responsible: group_with(officer, default_email: "tiefbau@example.org"))
    end

    it "mails the group address" do
      expect { submit }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_default_officer_group_email).with(report)
    end

    it "still mails the officers individually when the group is not only used for assignment" do
      set_setting("deficiency_reports.officer_groups_only_for_assignment", false)

      expect { submit }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_officer).with(report, officer)
    end

    context "when groups are only used for assignment" do
      before { set_setting("deficiency_reports.officer_groups_only_for_assignment", true) }

      it "does not mail the officers individually" do
        expect { submit }.not_to have_enqueued_mail(DeficiencyReportMailer, :notify_officer)
      end

      it "still gives the officers a notification but no email activity" do
        submit

        expect(Notification.where(user: officer.user, notifiable: report)).to exist
        expect(Activity.where(user: officer.user, action: "email")).not_to exist
      end

      it "still mails the group address" do
        expect { submit }.to have_enqueued_mail(DeficiencyReportMailer, :notify_default_officer_group_email)
      end
    end
  end

  describe "an officer group without a default email when groups are only used for assignment" do
    let(:report) { create(:deficiency_report, author: author, responsible: group_with(officer)) }

    it "still mails the officers individually" do
      set_setting("deficiency_reports.officer_groups_only_for_assignment", true)

      expect { submit }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_officer).with(report, officer)
    end
  end

  describe "administrators and deficiency report managers" do
    it "get the new report mail" do
      administrator = create(:administrator, user: create(:user, adm_email_on_new_deficiency_report: true)).user
      manager = create(:deficiency_report_manager).user

      expect { submit }
        .to have_enqueued_mail(NotificationServiceMailer, :new_deficiency_report).with(administrator.id, report.id)
        .and have_enqueued_mail(NotificationServiceMailer, :new_deficiency_report).with(manager.id, report.id)
    end
  end
end

require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

# config/schedule.rb runs both tasks every day at 6 am.
describe "Anliegen reminder tasks" do
  include ActiveJob::TestHelper

  def run_task(name)
    task = Rake::Task[name]
    task.reenable
    task.invoke
  end

  describe "reminders:not_assigned_deficiency_reports" do
    let!(:manager) { create(:deficiency_report_manager).user }
    let!(:administrator) do
      create(:administrator, user: create(:user, adm_email_on_new_deficiency_report: true)).user
    end
    let!(:silent_administrator) do
      create(:administrator, user: create(:user, adm_email_on_new_deficiency_report: false)).user
    end

    def unassigned_report(created:)
      create(:deficiency_report).tap do |report|
        report.update_columns(created_at: created, assigned_at: nil,
                              responsible_type: nil, responsible_id: nil)
      end
    end

    def run
      run_task("reminders:not_assigned_deficiency_reports")
    end

    it "mails every Anliegen manager and the administrators with their switch on" do
      report = unassigned_report(created: 14.days.ago)

      expect { run }
        .to have_enqueued_mail(NotificationServiceMailer, :not_assigned_deficiency_reports)
        .with(manager.id, [report.id])
        .and have_enqueued_mail(NotificationServiceMailer, :not_assigned_deficiency_reports)
        .with(administrator.id, [report.id])
        .and not_have_enqueued_mail(NotificationServiceMailer, :not_assigned_deficiency_reports)
        .with(silent_administrator.id, anything)
    end

    it "mails nobody about an Anliegen that is unassigned for less than 14 days" do
      report = unassigned_report(created: 13.days.ago)

      expect { run }.not_to have_enqueued_mail(NotificationServiceMailer, :not_assigned_deficiency_reports)
      expect(report.reload.responsible).to be_nil
    end

    # pins today's behaviour: the reminder only looks at the one day 14 days back, so an Anliegen
    # that stays unassigned is never mentioned again (not_assigned_deficiency_reports_reminder.rb:32)
    it "mails nobody about an Anliegen that is unassigned for longer than 14 days" do
      unassigned_report(created: 15.days.ago)

      expect { run }.not_to have_enqueued_mail(NotificationServiceMailer, :not_assigned_deficiency_reports)
    end

    it "mails nobody about an assigned Anliegen" do
      create(:deficiency_report, responsible: create(:deficiency_report_officer))
        .update_columns(created_at: 14.days.ago)

      expect { run }.not_to have_enqueued_mail(NotificationServiceMailer, :not_assigned_deficiency_reports)
    end
  end

  describe "reminders:overdue_deficiency_reports" do
    let(:status) { create(:deficiency_report_status, reminder_delay: 7) }
    let(:officer) { create(:deficiency_report_officer) }
    let(:oversight_officer) { create(:deficiency_report_officer, manage_all: true) }
    # CURRENT_DATE comes from the database session; anchoring to it keeps the windows exact.
    let(:db_today) { DeficiencyReport.connection.select_value("SELECT CURRENT_DATE").to_date }

    def stuck_report(days, **attributes)
      create(:deficiency_report, status: status, responsible: officer, **attributes).tap do |report|
        stuck_since = (db_today - days).midday
        report.update_columns(assigned_at: stuck_since, status_changed_at: stuck_since)
      end
    end

    def run
      run_task("reminders:overdue_deficiency_reports")
    end

    it "mails the responsible officer and the officers who manage all on the day the delay is reached" do
      oversight_officer
      report = stuck_report(7)

      expect { run }
        .to have_enqueued_mail(NotificationServiceMailer, :overdue_deficiency_reports)
        .with(officer.id, [report.id])
        .and have_enqueued_mail(NotificationServiceMailer, :overdue_deficiency_reports_overview)
        .with(oversight_officer.id, [report.id], [report.id])
    end

    it "mails only the overview, every day, for an Anliegen that is overdue for longer" do
      oversight_officer
      report = stuck_report(30)

      expect { run }
        .to have_enqueued_mail(NotificationServiceMailer, :overdue_deficiency_reports_overview)
        .with(oversight_officer.id, [report.id], [])
        .and not_have_enqueued_mail(NotificationServiceMailer, :overdue_deficiency_reports)
    end

    it "mails nobody before the delay is reached" do
      oversight_officer
      stuck_report(6)

      expect { run }
        .to not_have_enqueued_mail(NotificationServiceMailer, :overdue_deficiency_reports)
        .and not_have_enqueued_mail(NotificationServiceMailer, :overdue_deficiency_reports_overview)
    end

    it "mails nobody about an answered Anliegen" do
      oversight_officer
      stuck_report(7, official_answer: "Done")

      expect { run }
        .to not_have_enqueued_mail(NotificationServiceMailer, :overdue_deficiency_reports)
        .and not_have_enqueued_mail(NotificationServiceMailer, :overdue_deficiency_reports_overview)
    end
  end
end

require "rails_helper"

describe "Anliegen status change notifications from /adm", type: :request do
  include ActiveJob::TestHelper

  let(:manager) { create(:user).tap { |user| DeficiencyReportManager.create!(user: user) } }
  let(:open_status) { create(:deficiency_report_status, title: "Offen") }
  let(:done_status) { create(:deficiency_report_status, title: "Erledigt", archive_reports: true) }
  let(:report) { create(:deficiency_report, status: open_status) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(manager)
  end

  def change_status_to(status)
    patch adm_deficiency_reports_deficiency_report_path(report),
          params: { deficiency_report: { deficiency_report_status_id: status.id }}
  end

  def feedback_mail_jobs
    enqueued_jobs.select do |job|
      job["arguments"].first(2) == ["DeficiencyReportMailer", "send_feedback_form_link"]
    end
  end

  describe "the status mail to the reporter" do
    it "is sent when the status changes" do
      expect { change_status_to(done_status) }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_status_change).with(report)
    end

    it "is not sent when the status stays the same" do
      expect { change_status_to(open_status) }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_status_change)
    end

    # pins today's behaviour: unlike the official answer mail there is no reporter_mailable? check
    # (adm/deficiency_reports/deficiency_reports_controller.rb:495)
    it "is also sent for a report recorded under the reporter's own account" do
      report.update_column(:recorded_by_id, report.author_id)

      expect { change_status_to(done_status) }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_status_change).with(report)
    end
  end

  describe "the watchers" do
    let(:watcher) { create(:user) }

    before do
      create(:deficiency_report_watch, deficiency_report: report, user: watcher)
      create(:deficiency_report_watch, deficiency_report: report, user: manager)
    end

    it "are mailed about a status change" do
      expect { change_status_to(done_status) }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_watcher_about_change).with(report, watcher)
    end

    it "do not include the person who made the change" do
      expect { change_status_to(done_status) }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :notify_watcher_about_change).with(report, manager)
    end
  end

  describe "the feedback form link" do
    context "when the setting is on" do
      before { set_setting("deficiency_reports.send_feedback_form_link", true) }

      it "is sent after a change to a status that archives reports" do
        expect { change_status_to(done_status) }
          .to have_enqueued_mail(DeficiencyReportMailer, :send_feedback_form_link).with(report)
      end

      it "is scheduled 24 hours after the change" do
        change_status_to(done_status)

        expect(feedback_mail_jobs.size).to eq 1
        expect(Time.zone.at(feedback_mail_jobs.first[:at])).to be_within(1.minute).of(24.hours.from_now)
      end

      it "is not sent after a change to a status that keeps reports open" do
        in_progress = create(:deficiency_report_status, title: "In Bearbeitung", archive_reports: false)

        expect { change_status_to(in_progress) }
          .not_to have_enqueued_mail(DeficiencyReportMailer, :send_feedback_form_link)
      end

      it "is not sent when the status stays the same" do
        report.update_column(:deficiency_report_status_id, done_status.id)

        expect { change_status_to(done_status) }
          .not_to have_enqueued_mail(DeficiencyReportMailer, :send_feedback_form_link)
      end
    end

    it "is not sent when the setting is off" do
      set_setting("deficiency_reports.send_feedback_form_link", false)

      expect { change_status_to(done_status) }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :send_feedback_form_link)
    end
  end
end

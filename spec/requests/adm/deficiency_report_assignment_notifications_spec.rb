require "rails_helper"

describe "Anliegen assignment notifications from /adm", type: :request do
  include ActiveJob::TestHelper

  let(:manager) { create(:user).tap { |user| DeficiencyReportManager.create!(user: user) } }
  let(:officer) { create(:deficiency_report_officer) }
  let(:report) { create(:deficiency_report) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(manager)
  end

  def assign(responsible)
    value = responsible ? "#{responsible.class.name.demodulize}:#{responsible.id}" : ""

    patch adm_deficiency_reports_deficiency_report_path(report),
          params: { deficiency_report: { responsible: value }}
  end

  def group_with(*officers, default_email: nil)
    group = create(:deficiency_report_officer_group, default_email: default_email)
    officers.each do |member|
      create(:deficiency_report_officer_group_assignment, officer: member, officer_group: group)
    end
    group
  end

  describe "assigning an officer" do
    it "mails the officer" do
      expect { assign(officer) }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_officer).with(report, officer)
    end

    it "mails nobody when the officer was already responsible" do
      report.update!(responsible: officer)

      expect { assign(officer) }.not_to have_enqueued_mail(DeficiencyReportMailer, :notify_officer)
    end

    it "mails nobody when the assignment is removed" do
      report.update!(responsible: officer)

      expect { assign(nil) }.not_to have_enqueued_mail(DeficiencyReportMailer, :notify_officer)
    end

    it "does not send the assigned officer a watcher mail on top of the assignment mail" do
      create(:deficiency_report_watch, deficiency_report: report, user: officer.user)

      expect { assign(officer) }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :notify_watcher_about_change)
    end
  end

  describe "the watchers of an assigned report" do
    let(:watcher) { create(:user) }

    before do
      create(:deficiency_report_watch, deficiency_report: report, user: watcher)
      create(:deficiency_report_watch, deficiency_report: report, user: manager)
    end

    it "are mailed about the change" do
      expect { assign(officer) }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_watcher_about_change).with(report, watcher)
    end

    it "do not include the person who made the change" do
      expect { assign(officer) }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :notify_watcher_about_change).with(report, manager)
    end
  end

  describe "assigning an officer group without a default email" do
    it "mails every officer of the group" do
      colleague = create(:deficiency_report_officer)
      group = group_with(officer, colleague)

      expect { assign(group) }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_officer).with(report, officer)
        .and have_enqueued_mail(DeficiencyReportMailer, :notify_officer).with(report, colleague)
    end

    it "sends no group mail" do
      expect { assign(group_with(officer)) }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :notify_default_officer_group_email)
    end
  end

  describe "assigning an officer group with a default email" do
    let(:group) { group_with(officer, default_email: "tiefbau@example.org") }

    it "mails the group address" do
      expect { assign(group) }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_default_officer_group_email).with(report)
    end

    it "also mails the officers while groups are not only used for assignment" do
      expect { assign(group) }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_officer).with(report, officer)
    end

    context "when groups are only used for assignment" do
      before { set_setting("deficiency_reports.officer_groups_only_for_assignment", true) }

      it "still mails the group address" do
        expect { assign(group) }
          .to have_enqueued_mail(DeficiencyReportMailer, :notify_default_officer_group_email).with(report)
      end

      it "does not mail the officers individually" do
        expect { assign(group) }.not_to have_enqueued_mail(DeficiencyReportMailer, :notify_officer)
      end
    end
  end
end

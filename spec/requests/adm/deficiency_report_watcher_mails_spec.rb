require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

# The emails /adm sends to the people who follow an Anliegen (the bell) and to the people it is
# shared with, plus the second form ("administer") that saves the same fields as the edit form.
describe "Anliegen watcher and sharing emails from /adm", type: :request do
  include ActiveJob::TestHelper

  let(:manager) { create(:user).tap { |user| DeficiencyReportManager.create!(user: user) } }
  let(:open_status) { create(:deficiency_report_status, title: "Offen") }
  let(:done_status) { create(:deficiency_report_status, title: "Erledigt") }
  let(:report) { create(:deficiency_report, status: open_status) }
  let(:watcher) { create(:user) }
  let(:officer) { create(:deficiency_report_officer) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(manager)
  end

  def watch(user)
    create(:deficiency_report_watch, deficiency_report: report, user: user)
  end

  describe "sharing an Anliegen" do
    def share(*recipients)
      post share_adm_deficiency_reports_deficiency_report_path(report), params: { recipients: recipients }
    end

    it "mails the officer it is shared with and makes them a watcher" do
      expect { share("Officer:#{officer.id}") }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_shared_report)
        .with(report, officer.user, manager)

      expect(report.reload.watchers).to include officer.user
      expect(response).to redirect_to(adm_deficiency_reports_deficiency_report_path(report))
    end

    it "mails every officer of a group it is shared with, but not a group address" do
      group = create(:deficiency_report_officer_group, default_email: "tiefbau@example.org")
      create(:deficiency_report_officer_group_assignment, officer: officer, officer_group: group)

      expect { share("OfficerGroup:#{group.id}") }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_shared_report).once
        .with(report, officer.user, manager)
    end

    it "does not mail somebody who already watches the Anliegen" do
      watch(officer.user)

      expect { share("Officer:#{officer.id}") }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :notify_shared_report)

      expect(response).to redirect_to(adm_deficiency_reports_deficiency_report_path(report))
    end

    it "does not mail the person who shares" do
      own_officer = create(:deficiency_report_officer, user: manager)

      expect { share("Officer:#{own_officer.id}") }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :notify_shared_report)

      expect(report.reload.watchers).to be_empty
    end

    # pins today's behaviour: the job is queued, but the mailer itself drops an officer without an
    # address (deficiency_report_mailer.rb:110)
    it "delivers nothing to an officer without an email address" do
      colleague = create(:deficiency_report_officer)
      officer.user.update_column(:email, "")
      ActionMailer::Base.deliveries.clear

      perform_enqueued_jobs { share("Officer:#{officer.id}", "Officer:#{colleague.id}") }

      expect(report.reload.watchers).to include officer.user
      expect(ActionMailer::Base.deliveries.flat_map(&:to)).to eq [colleague.user.email]
    end
  end

  describe "a new internal note on an Anliegen" do
    def add_note
      post adm_deficiency_reports_memos_path,
           params: { memo: { text: "Called the reporter back.", memoable_type: "DeficiencyReport",
                             memoable_id: report.id }},
           headers: { "Accept" => "text/vnd.turbo-stream.html" }
    end

    it "mails the watchers but not the author of the note" do
      watch(watcher)
      watch(manager)

      expect { add_note }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_watcher_about_change).with(report, watcher)
        .and not_have_enqueued_mail(DeficiencyReportMailer, :notify_watcher_about_change)
        .with(report, manager)

      expect(report.memos.count).to eq 1
    end

    it "mails nobody when nobody watches" do
      expect { add_note }.not_to have_enqueued_mail(DeficiencyReportMailer, :notify_watcher_about_change)

      expect(report.memos.count).to eq 1
    end
  end

  describe "the official answer" do
    def save_answer(answer)
      patch update_official_answer_adm_deficiency_reports_deficiency_report_path(report),
            params: { deficiency_report: { official_answer: answer }},
            headers: { "Accept" => "text/vnd.turbo-stream.html" }
    end

    it "mails the watchers when it changes" do
      watch(watcher)

      expect { save_answer("Wird repariert.") }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_watcher_about_change).with(report, watcher)
    end

    it "mails no watcher when it is saved unchanged" do
      report.update!(official_answer: "Wird repariert.")
      watch(watcher)

      expect { save_answer("Wird repariert.") }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :notify_watcher_about_change)

      expect(response).to have_http_status(:ok)
    end
  end

  describe "changing the assignment" do
    def assign(value)
      patch adm_deficiency_reports_deficiency_report_path(report),
            params: { deficiency_report: { responsible: value, deficiency_report_status_id: status_id }}
    end

    let(:status_id) { open_status.id }

    before { watch(watcher) }

    it "mails the watchers when the assignment is removed, without an officer mail" do
      report.update!(responsible: officer)

      expect { assign("") }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_watcher_about_change).with(report, watcher)
        .and not_have_enqueued_mail(DeficiencyReportMailer, :notify_officer)

      expect(report.reload.responsible).to be_nil
    end

    it "mails no watcher when neither the assignment nor the status changes" do
      report.update!(responsible: officer)

      expect { assign("Officer:#{officer.id}") }
        .not_to have_enqueued_mail(DeficiencyReportMailer, :notify_watcher_about_change)

      expect(response).to redirect_to(adm_deficiency_reports_deficiency_report_path(report))
    end

    context "together with the status" do
      let(:status_id) { done_status.id }

      # pins today's behaviour: one save sends one watcher mail for the assignment and one for the
      # status (adm/deficiency_reports/deficiency_reports_controller.rb:489 and :496)
      it "mails each watcher twice" do
        expect { assign("Officer:#{officer.id}") }
          .to have_enqueued_mail(DeficiencyReportMailer, :notify_watcher_about_change)
          .with(report, watcher).twice
      end
    end
  end

  describe "the administer form" do
    def administer(**attributes)
      patch update_administer_adm_deficiency_reports_deficiency_report_path(report),
            params: { deficiency_report: attributes }
    end

    it "sends the status mail, the watcher mail and the officer mail like the edit form" do
      watch(watcher)

      expect { administer(deficiency_report_status_id: done_status.id, responsible: "Officer:#{officer.id}") }
        .to have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_status_change).with(report)
        .and have_enqueued_mail(DeficiencyReportMailer, :notify_officer).with(report, officer)
        .and have_enqueued_mail(DeficiencyReportMailer, :notify_watcher_about_change)
        .with(report, watcher).twice

      expect(response).to have_http_status(:ok)
    end

    it "sends the feedback form link 24 hours later after a status that archives the Anliegen" do
      set_setting("deficiency_reports.send_feedback_form_link", true)
      done_status.update!(archive_reports: true)

      expect { administer(deficiency_report_status_id: done_status.id) }
        .to have_enqueued_mail(DeficiencyReportMailer, :send_feedback_form_link).with(report)
        .at(a_value_within(1.minute).of(24.hours.from_now))
    end

    it "sends nothing when the status and the assignment stay the same" do
      expect { administer(deficiency_report_status_id: open_status.id, video_url: "https://example.org/v") }
        .to not_have_enqueued_mail(DeficiencyReportMailer, :notify_author_about_status_change)
        .and not_have_enqueued_mail(DeficiencyReportMailer, :notify_officer)

      expect(report.reload.video_url).to eq "https://example.org/v"
    end
  end
end

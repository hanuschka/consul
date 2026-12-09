require "rails_helper"

describe NotificationServiceMailer, "deficiency report mails" do
  let(:helpers) { Rails.application.routes.url_helpers }

  def default_subject(action, **options)
    I18n.t("custom.notification_service_mailers.#{action}.subject", locale: :en, **options)
  end

  def customize(action, subject:, body:)
    SiteCustomization::EmailTemplate.create!(
      projekt_phase: nil,
      mailer_class: "NotificationServiceMailer",
      mailer_action: action.to_s,
      locale: "en",
      subject: subject,
      body: body
    )
  end

  describe "#new_deficiency_report" do
    let(:user) { create(:user, email: "verwaltung@example.org") }
    let(:report) { create(:deficiency_report, title: "Schlagloch vor dem Rathaus") }
    let(:mail) { described_class.new_deficiency_report(user.id, report.id) }

    it "goes to the user" do
      expect(mail.to).to eq ["verwaltung@example.org"]
    end

    it "puts the report id and title into the subject" do
      expect(mail.subject).to eq default_subject(:new_deficiency_report,
                                                 identifier: "#{report.id}: Schlagloch vor dem Rathaus")
    end

    it "links to the report by its title" do
      body = mail.body.decoded

      expect(body).to include "#{user.recipient_greeting},"
      expect(body).to include "Schlagloch vor dem Rathaus"
      expect(body).to include helpers.deficiency_report_path(report)
    end

    it "cuts the title in the subject at 50 characters" do
      report = create(:deficiency_report, title: "x" * 80)

      mail = described_class.new_deficiency_report(user.id, report.id)

      expect(mail.subject).to eq default_subject(:new_deficiency_report,
                                                 identifier: "#{report.id}: #{"x" * 50}")
    end

    it "uses the customized template" do
      customize(:new_deficiency_report,
                subject: "Neu: {{ deficiency_report_title }}",
                body: "<p>Nr. {{ deficiency_report_id }}: {{ deficiency_report_url }}</p>")

      expect(mail.subject).to eq "Neu: Schlagloch vor dem Rathaus"
      expect(mail.body.decoded).to include "Nr. #{report.id}"
      expect(mail.body.decoded).to include helpers.deficiency_report_path(report)
    end
  end

  describe "#overdue_deficiency_reports" do
    let(:officer) { create(:deficiency_report_officer, user: create(:user, email: "sachbearbeitung@example.org")) }
    let(:report) { create(:deficiency_report, title: "Defekte Laterne", responsible: officer) }
    let(:mail) { described_class.overdue_deficiency_reports(officer.id, [report.id]) }

    it "goes to the officer" do
      expect(mail.to).to eq ["sachbearbeitung@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject).to eq default_subject(:overdue_deficiency_reports)
    end

    it "greets the officer and links to the overdue report" do
      body = mail.body.decoded

      expect(body).to include "#{officer.user.recipient_greeting},"
      expect(body).to include "Defekte Laterne"
      expect(body).to include helpers.deficiency_report_path(report)
    end

    it "uses the singular text for one report" do
      expect(mail.body.decoded).to include(
        I18n.t("custom.notification_service_mailers.overdue_deficiency_reports.p1_s", locale: :en)
      )
    end

    it "uses the plural text for several reports" do
      other = create(:deficiency_report, title: "Kaputte Bank", responsible: officer)

      mail = described_class.overdue_deficiency_reports(officer.id, [report.id, other.id])

      expect(mail.body.decoded).to include(
        I18n.t("custom.notification_service_mailers.overdue_deficiency_reports.p1_p", locale: :en)
      )
      expect(mail.body.decoded).to include helpers.deficiency_report_path(other)
    end

    it "uses the customized template with the number of reports" do
      customize(:overdue_deficiency_reports,
                subject: "{{ overdue_count }} offen", body: "<p>{{ recipient_greeting }}</p>")

      expect(mail.subject).to eq "1 offen"
    end
  end

  describe "#not_assigned_deficiency_reports" do
    let(:user) { create(:user, email: "leitung@example.org") }
    let(:report) { create(:deficiency_report, title: "Wilde Muellkippe") }
    let(:mail) { described_class.not_assigned_deficiency_reports(user.id, [report.id]) }

    it "goes to the user" do
      expect(mail.to).to eq ["leitung@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject).to eq default_subject(:not_assigned_deficiency_reports)
    end

    it "greets the user and links to the report" do
      body = mail.body.decoded

      expect(body).to include "#{user.recipient_greeting},"
      expect(body).to include "Wilde Muellkippe"
      expect(body).to include helpers.deficiency_report_path(report)
    end

    it "uses the singular text for one report" do
      expect(mail.body.decoded).to include(
        I18n.t("custom.notification_service_mailers.not_assigned_deficiency_reports.p1_s", locale: :en)
      )
    end

    it "uses the plural text for several reports" do
      other = create(:deficiency_report, title: "Verstopfter Gully")

      mail = described_class.not_assigned_deficiency_reports(user.id, [report.id, other.id])

      expect(mail.body.decoded).to include(
        I18n.t("custom.notification_service_mailers.not_assigned_deficiency_reports.p1_p", locale: :en)
      )
    end
  end

  describe "#new_comments_for_deficiency_report" do
    let(:report) { create(:deficiency_report, title: "Schlagloch vor dem Rathaus") }
    let(:last_notified_time) { 1.day.ago }
    let(:officer) { create(:deficiency_report_officer, user: create(:user, email: "sachbearbeitung@example.org")) }

    before do
      create(:comment, commentable: report, body: "Alter Kommentar", created_at: 3.days.ago)
      create(:comment, commentable: report, body: "Neuer Kommentar", created_at: 1.hour.ago)
    end

    context "for a single officer" do
      let(:mail) do
        described_class.with(officer: officer, initial: true)
                       .new_comments_for_deficiency_report(report, last_notified_time)
      end

      it "goes to the officer" do
        expect(mail.to).to eq ["sachbearbeitung@example.org"]
      end

      it "names the report in the subject" do
        expect(mail.subject).to eq default_subject(:new_comments_for_deficiency_report,
                                                   deficiency_report_title: "Schlagloch vor dem Rathaus")
      end

      it "lists only the comments since the last notification and links to the report" do
        body = mail.body.decoded

        expect(body).to include "#{officer.user.recipient_greeting},"
        expect(body).to include "Neuer Kommentar"
        expect(body).not_to include "Alter Kommentar"
        expect(body).to include helpers.deficiency_report_path(report)
      end

      it "says the comment was just assigned on the initial mail" do
        expect(mail.body.decoded).to include(
          I18n.t("custom.notification_service_mailers.new_comments_for_deficiency_report.p1_initial", locale: :en)
        )
      end

      it "words the follow-up mail as a reminder" do
        mail = described_class.with(officer: officer, initial: false)
                              .new_comments_for_deficiency_report(report, last_notified_time)

        expect(mail.body.decoded).to include(
          I18n.t("custom.notification_service_mailers.new_comments_for_deficiency_report.p1_reminder", locale: :en)
        )
      end

      it "cuts the report title in the subject at 30 characters" do
        report.update!(title: "y" * 60)

        expect(mail.subject).to eq default_subject(:new_comments_for_deficiency_report,
                                                   deficiency_report_title: ("y" * 60).truncate(30))
      end

      it "uses the customized template with the number of new comments" do
        customize(:new_comments_for_deficiency_report,
                  subject: "{{ comment_count }} neue Kommentare", body: "<p>{{ deficiency_report_url }}</p>")

        expect(mail.subject).to eq "1 neue Kommentare"
      end
    end

    context "for an officer group with a default email" do
      let(:group) { create(:deficiency_report_officer_group, default_email: "gruppe@example.org") }
      let(:report) do
        create(:deficiency_report, title: "Schlagloch vor dem Rathaus", responsible: group)
      end
      let(:mail) do
        described_class.with(initial: false).new_comments_for_deficiency_report(report, last_notified_time)
      end

      it "goes to the default email of the group" do
        expect(mail.to).to eq ["gruppe@example.org"]
      end

      # pins today's behaviour: without an officer the mail is always German, whatever the platform locale
      it "is written in German with a nameless greeting" do
        body = mail.body.decoded

        expect(body).to include "#{I18n.t("mailer.recipient_greeting.without_name", locale: :de)},"
        expect(body).to include(
          I18n.t("custom.notification_service_mailers.new_comments_for_deficiency_report.p1_reminder", locale: :de)
        )
        expect(mail.subject).to eq I18n.t(
          "custom.notification_service_mailers.new_comments_for_deficiency_report.subject",
          locale: :de, deficiency_report_title: "Schlagloch vor dem Rathaus"
        )
      end

      it "sends nothing when the group has no default email" do
        group.update!(default_email: nil)

        expect(mail.message).to be_a ActionMailer::Base::NullMail
      end
    end
  end
end

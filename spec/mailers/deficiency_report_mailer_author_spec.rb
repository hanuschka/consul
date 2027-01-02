require "rails_helper"

describe DeficiencyReportMailer do
  let(:helpers) { Rails.application.routes.url_helpers }
  let(:author) { create(:user, email: "melder@example.org") }
  let(:status) do
    create(:deficiency_report_status, title: "Erledigt", notice_text: "<p>Die Laterne leuchtet wieder.</p>")
  end
  let(:report) { create(:deficiency_report, title: "Laterne defekt", author: author, status: status) }

  describe "#notify_author_about_status_change" do
    let(:mail) { described_class.notify_author_about_status_change(report) }

    it "goes to the reporter" do
      expect(mail.to).to eq ["melder@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject)
        .to eq I18n.t("custom.deficiency_reports.mailers.notify_author_about_status_change.subject",
                      locale: author.locale)
    end

    it "links to the report and shows the notice text of the new status" do
      body = mail.body.decoded

      expect(body).to include helpers.deficiency_report_path(report)
      expect(body).to include "Die Laterne leuchtet wieder."
    end

    it "leaves out the notice paragraph when the status has no notice text" do
      status.update!(notice_text: "")

      expect(mail.body.decoded).not_to include "Die Laterne leuchtet wieder."
    end

    it "uses a customized template with the status name and notice text" do
      SiteCustomization::EmailTemplate.create!(
        mailer_class: "DeficiencyReportMailer",
        mailer_action: "notify_author_about_status_change",
        locale: author.locale,
        subject: "Neuer Status: {{ status_name }}",
        body: "<p>{{ deficiency_report_title }}: {{ status_notice_text }}</p>"
      )

      expect(mail.subject).to eq "Neuer Status: Erledigt"
      expect(mail.body.decoded).to include "Laterne defekt"
      expect(mail.body.decoded).to include "Die Laterne leuchtet wieder."
    end
  end

  describe "#send_feedback_form_link" do
    let(:mail) { described_class.send_feedback_form_link(report) }

    it "goes to the reporter" do
      expect(mail.to).to eq ["melder@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject)
        .to eq I18n.t("custom.deficiency_reports.mailers.send_feedback_form_link.subject", locale: author.locale)
    end

    it "links to the feedback form of the report and names the status" do
      body = mail.body.decoded

      expect(body).to include helpers.new_deficiency_report_feedback_form_path(report)
      expect(body).to include "Erledigt"
    end

    it "uses a customized template with the feedback form url" do
      SiteCustomization::EmailTemplate.create!(
        mailer_class: "DeficiencyReportMailer",
        mailer_action: "send_feedback_form_link",
        locale: author.locale,
        subject: "Ihre Meinung zu {{ deficiency_report_title }}",
        body: "<p>Hier: {{ feedback_form_url }}</p>"
      )

      expect(mail.subject).to eq "Ihre Meinung zu Laterne defekt"
      expect(mail.body.decoded).to include helpers.new_deficiency_report_feedback_form_path(report)
    end
  end

  describe "#management_report" do
    let(:scope) { "custom.deficiency_reports.mailers.management_report" }
    let(:profile) { create(:deficiency_report_report_profile, name: "Weekly north") }
    let(:management_report) do
      DeficiencyReport::ManagementReport.create!(
        report_profile: profile, profile_name: "Weekly north",
        building_blocks: DeficiencyReport::ReportProfile::BUILDING_BLOCKS,
        period_start: Time.zone.local(2026, 11, 2, 8, 0), period_end: Time.zone.local(2026, 11, 9, 8, 0),
        status: :completed, generated_at: Time.zone.local(2026, 11, 9, 8, 0),
        figures: {
          "incoming_and_closed" => { "incoming" => 4, "closed" => 2 },
          "status_overview" => [{ "name" => "Received", "count" => 3 }],
          "top_categories" => [{ "name" => "Street lighting", "count" => 5 }],
          "open_and_overdue" => { "open" => 7, "overdue" => 1 },
          "notable_items" => [{ "id" => 42, "title" => "Broken lamp", "comments" => 2, "supports" => 3 }]
        },
        sections: [{ "building_block" => "frequent_topics",
                     "statements" => [{ "text" => "Many reports concern street lighting.", "report_ids" => [] }] }]
      )
    end
    let(:mail) { described_class.management_report(management_report, "buergermeister@example.org") }

    before { set_setting("mailer_from_deficiency_report_address", "anliegen@example.org") }

    it "goes to the given address" do
      expect(mail.to).to eq ["buergermeister@example.org"]
    end

    it "is sent from the deficiency report address" do
      expect(mail.from).to eq ["anliegen@example.org"]
    end

    it "names the profile and the end of the period in the subject, in German" do
      expect(mail.subject).to eq I18n.t(scope + ".subject", name: "Weekly north", period_end: "09.11.2026",
                                                           locale: :de)
    end

    it "attaches the report as a PDF named after the report" do
      attachment = mail.attachments.first

      expect(mail.attachments.size).to eq 1
      expect(attachment.filename).to eq "bericht_#{management_report.id}.pdf"
      expect(attachment.mime_type).to eq "application/pdf"
      expect(attachment.body.decoded).to start_with "%PDF"
    end

    it "is a multipart mail with a text and an html part" do
      expect(mail.html_part).to be_present
      expect(mail.text_part).to be_present
    end

    it "summarizes the period and the figures in both parts" do
      incoming = I18n.t("adm.deficiency_reports.management_reports.figures.incoming", locale: :de)

      [mail.html_part, mail.text_part].each do |part|
        expect(part.decoded).to include "Weekly north"
        expect(part.decoded).to include "02.11.2026"
        expect(part.decoded).to include "09.11.2026"
      end

      expect(mail.text_part.decoded).to include "#{incoming}: 4"
      expect(Nokogiri::HTML(mail.html_part.decoded).text.squish).to include "4 #{incoming}"
    end

    it "compares the figures with the previous period in both parts" do
      management_report.figures["incoming_and_closed"]["incoming_previous_period"] = 1
      change = I18n.t("adm.deficiency_reports.management_reports.figures.changed", difference: "+3", locale: :de)

      expect(mail.text_part.decoded).to include ": 4 (#{change})"
      expect(Nokogiri::HTML(mail.html_part.decoded).text.squish).to include change
    end

    it "greets an account recipient by name" do
      recipient = create(:user)
      mail = described_class.management_report(management_report, recipient.email, recipient)
      greeting = I18n.with_locale(:de) { recipient.recipient_greeting }

      expect(mail.text_part.decoded).to include "#{greeting},"
    end

    it "greets a plain address recipient without a name" do
      greeting = I18n.t("mailers.shared.greeting_without_name", locale: :de)

      expect(mail.text_part.decoded).to include greeting
    end
  end
end

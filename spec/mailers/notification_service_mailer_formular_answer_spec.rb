require "rails_helper"

describe NotificationServiceMailer do
  describe "#new_formular_answer" do
    let(:projekt) { create(:projekt) }
    let(:phase) { create(:formular_phase, projekt: projekt) }
    let(:staff) { create(:user, adm_email_on_new_formular_answer: true) }
    let(:formular_answer) do
      FormularAnswer.create!(formular: phase.formular,
                             answers: { "secret" => "Private answer of the citizen" })
    end

    def mail
      described_class.new_formular_answer(staff.id, formular_answer.id)
    end

    def body_of(mail)
      mail.body.decoded
    end

    it "goes to the staff member" do
      expect(mail.to).to eq [staff.email]
      expect(mail.subject).to eq I18n.t("custom.notification_service_mailers.new_formular_answer.subject")
    end

    it "names projekt and phase and links to the entries of the phase in /adm" do
      body = body_of(mail)

      expect(body).to include CGI.escapeHTML(projekt.page.title)
      expect(body).to include CGI.escapeHTML(phase.title)
      expect(body).to include "/adm/projekts/phases/#{phase.id}/formular_answers"
      expect(body).to include I18n.t("custom.notification_service_mailers.new_formular_answer.link")
    end

    it "contains none of the answers" do
      expect(body_of(mail)).not_to include "Private answer of the citizen"
    end

    context "with a customized email template for the phase" do
      before do
        SiteCustomization::EmailTemplate.create!(
          projekt_phase: phase,
          mailer_class: "NotificationServiceMailer",
          mailer_action: "new_formular_answer",
          locale: "en",
          subject: "Entry in {{ phase_title }}",
          body: "{{ projekt_title }}: {{ answers_url }}"
        )
      end

      it "renders the template with the variables the editor offers" do
        expect(mail.subject).to eq "Entry in #{phase.title}"
        expect(body_of(mail)).to include "/adm/projekts/phases/#{phase.id}/formular_answers"
      end
    end

    it "is offered for customization in the form phase" do
      expect(phase.customizable_email_templates)
        .to include ["NotificationServiceMailer", "new_formular_answer"]
    end
  end
end

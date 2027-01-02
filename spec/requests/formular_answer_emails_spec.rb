require "rails_helper"

# The two emails a submitted form can send: the confirmation to the address typed into the form
# (formular_answer_confirmation) and the notice to the account of the person who submitted it
# (formular_answer_created).
describe "Emails after a citizen submits a form", type: :request do
  include ActiveJob::TestHelper

  let(:phase) do
    create(:formular_phase, active: true, user_status: "registered",
                            start_date: 1.day.ago, end_date: 1.day.from_now)
  end
  let(:formular) { phase.formular }
  let!(:name_field) { formular.formular_fields.create!(name: "Name", kind: "string", required: true) }
  let(:submitter) { create(:user, email: "lena@consul.dev") }

  def add_confirmation_field
    formular.formular_fields.create!(name: "E-Mail", kind: "email", email_for_confirmation: "1")
  end

  def submit(answers)
    perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob) do
      post formular_answers_path, params: { formular_answer: { formular_id: formular.id, answers: answers }}
    end
  end

  def delivered_to
    ActionMailer::Base.deliveries.map(&:to)
  end

  before do
    InvisibleCaptcha.timestamp_enabled = false
    login_as(submitter)
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  context "the form asks for an address to confirm to" do
    let!(:email_field) { add_confirmation_field }

    it "sends the confirmation to the typed address and the notice to the account" do
      expect do
        post formular_answers_path, params: { formular_answer: { formular_id: formular.id, answers: {
          name_field.key => "Lena Vogt", email_field.key => "other@consul.dev"
        }}}
      end.to have_enqueued_mail(Mailer, :formular_answer_confirmation)
        .and have_enqueued_mail(Mailer, :formular_answer_created)

      perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob)
      expect(delivered_to).to contain_exactly(["other@consul.dev"], ["lena@consul.dev"])
    end

    it "sends only the confirmation when the typed address is the account address" do
      submit(name_field.key => "Lena Vogt", email_field.key => "LENA@consul.dev")

      expect(FormularAnswer.count).to eq 1
      expect(ActionMailer::Base.deliveries.size).to eq 1
      expect(ActionMailer::Base.deliveries.first.subject)
        .to eq I18n.t("mailers.formular_answer_confirmation.subject")
    end

    it "sends only the notice to the account when the address field was left empty" do
      submit(name_field.key => "Lena Vogt")

      expect(FormularAnswer.count).to eq 1
      expect(delivered_to).to eq [["lena@consul.dev"]]
    end

    it "uses the subject set on the address field" do
      email_field.update!(options: email_field.options.merge("email_for_confirmation_subject" => "Thanks"))

      submit(name_field.key => "Lena Vogt", email_field.key => "other@consul.dev")

      expect(ActionMailer::Base.deliveries.map(&:subject)).to include "Thanks"
    end

    it "sends nothing when the answer is not saved" do
      expect do
        post formular_answers_path, params: { formular_answer: { formular_id: formular.id, answers: {
          email_field.key => "other@consul.dev"
        }}}
      end.not_to have_enqueued_mail(Mailer, :formular_answer_confirmation)

      expect(FormularAnswer.count).to eq 0
      expect(response).to have_http_status(:redirect)
    end

    # pins today's behaviour: accounts with a placeholder address (guests) get no notice
    it "delivers no formular_answer_created to an account with a placeholder address" do
      submitter.update_columns(email: "guest-key@example.com")

      submit(name_field.key => "Lena Vogt", email_field.key => "other@consul.dev")

      expect(FormularAnswer.count).to eq 1
      expect(delivered_to).to eq [["other@consul.dev"]]
    end
  end

  context "the form has no address field for a confirmation" do
    it "sends only the notice to the account" do
      submit(name_field.key => "Lena Vogt")

      expect(FormularAnswer.count).to eq 1
      expect(delivered_to).to eq [["lena@consul.dev"]]
      expect(ActionMailer::Base.deliveries.first.subject)
        .to eq I18n.t("mailers.formular_answer_created.subject")
    end
  end

  context "staff of the projekt" do
    let(:staff_subject) { I18n.t("custom.notification_service_mailers.new_formular_answer.subject") }

    def staff_member(flag:)
      user = create(:user, adm_email_on_new_formular_answer: flag)
      manager = create(:projekt_manager, user: user)
      create(:projekt_manager_assignment, :get_notifications,
             projekt: phase.projekt, projekt_manager: manager)
      user
    end

    def staff_mails
      ActionMailer::Base.deliveries.select { |mail| mail.subject == staff_subject }
    end

    it "get no email when nobody switched on emails for new form entries" do
      staff_member(flag: false)

      submit(name_field.key => "Lena Vogt")

      expect(FormularAnswer.count).to eq 1
      expect(staff_mails).to be_empty
      expect(delivered_to).to eq [["lena@consul.dev"]]
    end

    it "get one email per entry when they switched on emails for new form entries" do
      notified = staff_member(flag: true)

      submit(name_field.key => "Lena Vogt")

      expect(staff_mails.map(&:to)).to eq [[notified.email]]
      expect(staff_mails.first.body.decoded).not_to include "Lena Vogt"
      expect(delivered_to).to include ["lena@consul.dev"]
    end

    it "get no email when the answer is not saved" do
      staff_member(flag: true)

      submit({})

      expect(FormularAnswer.count).to eq 0
      expect(staff_mails).to be_empty
    end
  end
end

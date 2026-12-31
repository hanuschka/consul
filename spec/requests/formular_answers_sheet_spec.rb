require "rails_helper"

# What the browser gets back from the formular of the new design: the sheet with its errors,
# the thanks, and the sheet again for the answer to a follow-up letter.
describe "Formular answers in the new design" do
  let(:phase) do
    create(:formular_phase, active: true, user_status: "registered",
                            start_date: 1.day.ago, end_date: 1.day.from_now)
  end
  let(:formular) { phase.formular }
  let!(:name_field) { formular.formular_fields.create!(name: "Name", kind: "string", required: true) }
  let(:submitter) { create(:user) }

  before do
    InvisibleCaptcha.timestamp_enabled = false
    login_as(submitter)
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  def submit(answers)
    post formular_answers_path, xhr: true,
                                params: { formular_answer: { formular_id: formular.id, answers: answers }}
  end

  it "sends the sheet back with the errors and without a second submit handler" do
    submit(name_field.key => "")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("formular-errors")
    expect(response.body).to include("App.FormularSheet.afterErrors();")
    expect(response.body).not_to include("handleRemote")
  end

  it "puts the thanks in place of the sheet" do
    submit(name_field.key => "Lena Vogt")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("formular-done")
    expect(response.body).to include("App.FormularSheet.afterDone();")
    expect(response.body).to include("Lena Vogt")
  end

  describe "answering a follow-up letter" do
    let!(:follow_up_field) do
      formular.formular_fields.create!(name: "Rückmeldung", kind: "string", follow_up: true, required: true)
    end
    let(:answer) { formular.formular_answers.create!(answers: { name_field.key => "Lena Vogt" }) }
    let(:recipient) do
      letter = FormularFollowUpLetter.create!(formular: formular, subject: "Ihre Meinung", body: "Bitte ergänzen")
      FormularFollowUpLetterRecipient.create!(formular_follow_up_letter: letter, formular_answer: answer)
    end

    def reply(text)
      patch formular_answer_path(answer), xhr: true, params: {
        token: recipient.reload.subscription_token,
        formular_answer: { answers: { follow_up_field.key => text }}
      }
    end

    before { logout }

    it "sends the sheet back when a required entry is missing, and keeps the token" do
      reply("")

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("formular-errors")
      expect(response.body).to include(recipient.subscription_token)
      expect(answer.reload.answers).to eq(name_field.key => "Lena Vogt")
    end

    it "sends the sheet back with the format error when an email address is invalid" do
      email_field = formular.formular_fields.create!(name: "E-Mail", kind: "email", follow_up: true)

      patch formular_answer_path(answer), xhr: true, params: {
        token: recipient.reload.subscription_token,
        formular_answer: { answers: { follow_up_field.key => "Ja, gern", email_field.key => "keine-adresse" }}
      }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("formular-errors")
      expect(response.body).to include(I18n.t("custom.formular_answer.errors.format"))
      expect(answer.reload.answers).to eq(name_field.key => "Lena Vogt")
    end

    it "thanks for a complete answer" do
      reply("Ja, gern")

      expect(response.body).to include("formular-done")
      expect(answer.reload.answers[follow_up_field.key]).to eq "Ja, gern"
    end

    describe "without JavaScript" do
      let(:form_url) { page_url(phase.projekt.page.slug, token: recipient.reload.subscription_token) }

      def reply_without_javascript(text)
        patch formular_answer_path(answer), headers: { "Referer" => form_url }, params: {
          token: recipient.reload.subscription_token,
          formular_answer: { answers: { follow_up_field.key => text }}
        }
      end

      it "goes back to the form with the error when a required entry is missing" do
        reply_without_javascript("")

        expect(response).to redirect_to(form_url)
        expect(flash[:alert]).to eq I18n.t("custom.formular_answer.errors.blank")
        expect(answer.reload.answers).to eq(name_field.key => "Lena Vogt")
      end

      it "goes back to the form with the thanks for a complete answer" do
        reply_without_javascript("Ja, gern")

        expect(response).to redirect_to(form_url)
        expect(flash[:notice]).to eq I18n.t("custom.formular_answer.notifications.success")
        expect(answer.reload.answers[follow_up_field.key]).to eq "Ja, gern"
      end
    end
  end
end

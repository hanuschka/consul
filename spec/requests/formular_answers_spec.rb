require "rails_helper"

describe "Formular answers" do
  let(:phase) do
    create(:formular_phase, active: true, user_status: "registered",
                            start_date: 1.day.ago, end_date: 1.day.from_now)
  end
  let(:formular) { phase.formular }
  let!(:name_field) { formular.formular_fields.create!(name: "Name", kind: "string", required: true) }
  let!(:email_field) do
    formular.formular_fields.create!(name: "E-Mail", kind: "email", email_for_confirmation: "1")
  end
  let(:follow_up_field) do
    formular.formular_fields.create!(name: "Rückmeldung", kind: "string", follow_up: true)
  end

  describe "submitting the form" do
    let(:submitter) { create(:user, email: "lena@beispiel.de") }

    def submit(answers)
      post formular_answers_path, params: { formular_answer: { formular_id: formular.id, answers: answers } }
    end

    before do
      InvisibleCaptcha.timestamp_enabled = false
      login_as(submitter)
    end

    after { InvisibleCaptcha.timestamp_enabled = true }

    it "saves the answers of a citizen who may take part" do
      expect { submit(name_field.key => "Lena Vogt", email_field.key => "lena@beispiel.de") }
        .to change(FormularAnswer, :count).by(1)

      answer = FormularAnswer.last
      expect(answer.answers).to eq(name_field.key => "Lena Vogt", email_field.key => "lena@beispiel.de")
      expect(answer.submitter_id).to eq submitter.id
      expect(answer.original_submitter_email).to eq "lena@beispiel.de"
    end

    it "queues the confirmation and the account notice, whatever address was typed" do
      expect { submit(name_field.key => "Lena Vogt", email_field.key => "lena@beispiel.de") }
        .to have_enqueued_mail(Mailer, :formular_answer_confirmation)
        .and have_enqueued_mail(Mailer, :formular_answer_created)
    end

    it "does not save an answer without a required field" do
      expect { submit(email_field.key => "lena@beispiel.de") }.not_to change(FormularAnswer, :count)
    end

    it "does not save an answer with an invalid email address" do
      expect { submit(name_field.key => "Lena Vogt", email_field.key => "keine-adresse") }
        .not_to change(FormularAnswer, :count)
    end

    it "does not save answers once the phase has ended" do
      phase.update!(end_date: 1.day.ago)

      expect { submit(name_field.key => "Lena Vogt") }.not_to change(FormularAnswer, :count)
    end

    it "does not save answers after the cutoff date, even while the phase is running" do
      phase.settings.find_by!(key: "option.general.primary_formular_cutoff_date")
           .update!(value: 1.day.ago.to_date.to_s)

      expect { submit(name_field.key => "Lena Vogt") }.not_to change(FormularAnswer, :count)
    end

    context "in a phase open to guests" do
      before { phase.update!(user_status: "guest") }

      it "holds a signed-in citizen to the submissions limit" do
        expect { submit(name_field.key => "Lena Vogt") }.to change(FormularAnswer, :count).by(1)
        expect { submit(name_field.key => "Lena Vogt") }.not_to change(FormularAnswer, :count)
      end
    end

    context "as an administrator" do
      let(:submitter) { create(:administrator).user }

      it "saves the answers even after the phase has ended" do
        phase.update!(end_date: 1.day.ago)

        expect { submit(name_field.key => "Lena Vogt") }.to change(FormularAnswer, :count).by(1)
      end
    end
  end

  describe "answering a follow-up letter" do
    let(:answer) do
      formular.formular_answers.create!(answers: { name_field.key => "Lena Vogt" })
    end
    let(:recipient) do
      letter = FormularFollowUpLetter.create!(formular: formular, subject: "Ihre Meinung", body: "Bitte ergänzen")
      FormularFollowUpLetterRecipient.create!(formular_follow_up_letter: letter, formular_answer: answer)
    end

    it "saves only the follow-up answers with the token from the letter, without logging in" do
      patch formular_answer_path(answer), xhr: true, params: {
        token: recipient.reload.subscription_token,
        formular_answer: { answers: { name_field.key => "Erika Muster", follow_up_field.key => "Ja, gern" } }
      }

      expect(answer.reload.answers).to eq(name_field.key => "Lena Vogt", follow_up_field.key => "Ja, gern")
    end

    it "refuses the token from the letter on another answer" do
      other_answer = formular.formular_answers.create!(answers: { name_field.key => "Jonas Berg" })

      patch formular_answer_path(other_answer), params: {
        token: recipient.reload.subscription_token,
        formular_answer: { answers: { name_field.key => "Erika Muster", follow_up_field.key => "Ja, gern" } }
      }

      expect(response).to redirect_to(root_path)
      expect(other_answer.reload.answers).to eq(name_field.key => "Jonas Berg")
    end
  end

  describe "changing an answer without a letter" do
    let(:submitter) { create(:user) }
    let(:answer) do
      formular.formular_answers.create!(answers: { name_field.key => "Lena Vogt" }, submitter: submitter)
    end

    it "saves the follow-up answers on the participant's own answer" do
      phase.settings.find_by!(key: "option.general.submissions_limit").update!(value: "0")
      login_as(submitter)

      patch formular_answer_path(answer), xhr: true, params: {
        formular_answer: { answers: { follow_up_field.key => "Ja, gern" } }
      }

      expect(answer.reload.answers).to eq(name_field.key => "Lena Vogt", follow_up_field.key => "Ja, gern")
    end

    it "refuses a participant changing someone else's answer" do
      login_as(create(:user))

      patch formular_answer_path(answer), params: {
        formular_answer: { answers: { follow_up_field.key => "Ja, gern" } }
      }

      expect(response).to redirect_to(root_path)
      expect(answer.reload.answers).to eq(name_field.key => "Lena Vogt")
    end
  end
end

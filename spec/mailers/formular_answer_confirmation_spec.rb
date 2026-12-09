require "rails_helper"

describe Mailer do
  describe "the formular answer confirmation email" do
    let(:formular) { create(:formular_phase).formular }

    it "goes to the address typed into the email field marked for confirmation" do
      field = formular.formular_fields.create!(name: "E-Mail", kind: "email", email_for_confirmation: "1")
      answer = formular.formular_answers.create!(answers: { field.key => "lena@beispiel.de" })

      Mailer.formular_answer_confirmation(answer).deliver_now

      expect(ActionMailer::Base.deliveries.last.to).to eq ["lena@beispiel.de"]
    end

    it "is not sent when no email field is marked for confirmation" do
      field = formular.formular_fields.create!(name: "E-Mail", kind: "email")
      answer = formular.formular_answers.create!(answers: { field.key => "lena@beispiel.de" })

      expect { Mailer.formular_answer_confirmation(answer).deliver_now }
        .not_to change { ActionMailer::Base.deliveries.count }
    end
  end
end

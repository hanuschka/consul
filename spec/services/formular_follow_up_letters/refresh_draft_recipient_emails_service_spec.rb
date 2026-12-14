require "rails_helper"

describe FormularFollowUpLetters::RefreshDraftRecipientEmailsService do
  let(:formular) { create(:formular_phase).formular }
  let!(:email_field) do
    formular.formular_fields.create!(name: "E-Mail", kind: "email", email_for_confirmation: "0")
  end
  let(:answer) { formular.formular_answers.create!(answers: { email_field.key => " anna@consul.dev " }) }

  def recipient_of(sent_at:)
    letter = FormularFollowUpLetter.create!(formular: formular, subject: "Your opinion", sent_at: sent_at)
    FormularFollowUpLetterRecipient.create!(formular_follow_up_letter: letter, formular_answer: answer)
  end

  it "gives draft recipients the address of the current confirmation field and leaves sent letters alone" do
    draft_recipient = recipient_of(sent_at: nil)
    sent_recipient = recipient_of(sent_at: Time.zone.today)
    email_field.update!(email_for_confirmation: "1")

    described_class.call(formular)

    expect(draft_recipient.reload.email).to eq "anna@consul.dev"
    expect(sent_recipient.reload.email).to be_nil
  end

  it "takes the address away from draft recipients once the formular sends no confirmation" do
    email_field.update!(email_for_confirmation: "1")
    draft_recipient = recipient_of(sent_at: nil)
    described_class.call(formular)
    email_field.update!(email_for_confirmation: "0")

    expect { described_class.call(formular) }
      .to change { draft_recipient.reload.email }.from("anna@consul.dev").to(nil)
  end
end

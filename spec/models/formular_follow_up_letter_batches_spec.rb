require "rails_helper"

# How a follow-up letter (Mailer#formular_follow_up_letter) is spread over time when it is sent.
describe FormularFollowUpLetter do
  let(:phase) { create(:formular_phase) }
  let(:formular) { phase.formular }
  let!(:email_field) do
    formular.formular_fields.create!(name: "E-Mail", kind: "email", email_for_confirmation: "1")
  end
  let(:letter) do
    FormularFollowUpLetter.create!(formular: formular, subject: "Your opinion", body: "Details")
  end

  def add_recipient(email)
    answer = formular.formular_answers.create!(answers: { email_field.key => email })
    FormularFollowUpLetterRecipient.create!(formular_follow_up_letter: letter, formular_answer: answer, email: email)
  end

  it "sends the first thousand recipients at once and each further thousand 20 minutes later" do
    first = add_recipient("first@consul.dev")
    second = add_recipient("second@consul.dev")
    allow(letter).to receive(:recipients_in_batches).and_return([[first], [second]])
    allow(Mailer).to receive(:delay).and_call_original

    freeze_time do
      letter.deliver

      expect(Mailer).to have_received(:delay).with(run_at: Time.current).once
      expect(Mailer).to have_received(:delay).with(run_at: 20.minutes.from_now).once
    end

    expect(ActionMailer::Base.deliveries.map(&:to)).to eq [["first@consul.dev"], ["second@consul.dev"]]
  end

  it "skips recipients without an address and logs only the ones it mails" do
    add_recipient("anna@consul.dev")
    add_recipient("")

    expect { letter.deliver }.to change { ActionMailer::Base.deliveries.size }.by(1)

    expect(letter.email_activities.pluck(:email)).to eq ["anna@consul.dev"]
  end

  it "groups the recipients that have an address in batches of a thousand" do
    anna = add_recipient("anna@consul.dev")
    add_recipient("")
    expect_any_instance_of(ActiveRecord::Relation).to receive(:find_in_batches).with(hash_including(batch_size: 1000)).at_least(:once).and_call_original

    expect(letter.recipients_in_batches.to_a).to eq [[anna]]
  end
end

require "rails_helper"

describe FormularFollowUpLetters::UpdateRecipientsService do
  let(:formular) { create(:formular_phase).formular }
  let(:letter) { FormularFollowUpLetter.create!(formular: formular, subject: "Your opinion") }
  let(:anna) { formular.formular_answers.create! }
  let(:ben) { formular.formular_answers.create! }
  let(:carl) { formular.formular_answers.create! }

  def recipient_answers
    letter.recipients.map(&:formular_answer)
  end

  it "adds the chosen answers it is shown, drops the unchosen ones and keeps the answers it is not shown" do
    FormularFollowUpLetterRecipient.create!(formular_follow_up_letter: letter, formular_answer: anna)
    FormularFollowUpLetterRecipient.create!(formular_follow_up_letter: letter, formular_answer: carl)

    described_class.call(letter, shown_answer_ids: [anna.id, ben.id], chosen_answer_ids: [ben.id])

    expect(recipient_answers).to match_array [ben, carl]
    expect(letter.recipients.find_by(formular_answer: ben).subscription_token).to be_present
  end

  it "adds an answer that is chosen twice only once" do
    FormularFollowUpLetterRecipient.create!(formular_follow_up_letter: letter, formular_answer: anna)

    described_class.call(letter, shown_answer_ids: [anna.id, ben.id], chosen_answer_ids: [anna.id, ben.id])

    expect(recipient_answers).to match_array [anna, ben]
  end
end

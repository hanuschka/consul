require "rails_helper"

describe FormularAnswer do
  let(:formular) { create(:formular_phase).formular }
  let(:text_field) { formular.formular_fields.create!(name: "Name", kind: "string") }
  let(:choice_field) do
    formular.formular_fields.create!(name: "Angebot", kind: "checkbox",
                                     drop_down_options: "Obst, Gemüse, Käse")
  end

  describe "#answer_text" do
    it "joins the ticked choices of a multiple choice with commas" do
      answer = formular.formular_answers.create!(answers: { choice_field.key => %w[Obst Käse] })

      expect(answer.reload.answer_text(choice_field)).to eq "Obst, Käse"
    end

    it "joins them with semicolons once a ticked choice contains a comma" do
      answer = formular.formular_answers.create!(
        answers: { choice_field.key => ["Aufbau, Abbau und Transport", "Käse"] }
      )

      expect(answer.reload.answer_text(choice_field)).to eq "Aufbau, Abbau und Transport; Käse"
    end

    it "keeps every other answer as it was given" do
      answer = formular.formular_answers.create!(answers: { text_field.key => "Lena Vogt" })

      expect(answer.answer_text(text_field)).to eq "Lena Vogt"
      expect(answer.answer_text(choice_field)).to be_nil
    end
  end
end

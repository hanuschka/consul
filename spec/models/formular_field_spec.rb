require "rails_helper"

describe FormularField do
  let(:formular) { create(:formular_phase).formular }

  it "offers exactly the field types of the form builder" do
    expect(FormularField::KINDS)
      .to eq %w[string textarea email date dropdown checkbox image document description]

    FormularField::KINDS.each do |kind|
      expect(formular.formular_fields.build(name: "Feld", kind: kind)).to be_valid
    end
  end

  it "rejects any other field type" do
    expect(formular.formular_fields.build(name: "Feld", kind: "radio")).not_to be_valid
  end

  describe "a multiple choice" do
    let(:field) do
      formular.formular_fields.create!(name: "Angebot", kind: "checkbox",
                                       drop_down_options: " Obst, Gemüse,, Käse ")
    end

    it "is the only field type whose answer is a list" do
      expect(field).to be_multiple_choice
      expect(formular.formular_fields.build(name: "Feld", kind: "dropdown")).not_to be_multiple_choice
    end

    it "keeps its choices in the order they were entered, without empty entries" do
      expect(FormularField.find(field.id).choices).to eq %w[Obst Gemüse Käse]
    end
  end
end

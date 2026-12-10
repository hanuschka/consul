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

  describe "choices entered one per line" do
    let(:lines) { " Aufbau, Abbau und Transport \r\n\r\nKuchenverkauf\nKuchenverkauf\n" }
    let(:field) { formular.formular_fields.create!(name: "Hilfe", kind: "checkbox", choices_text: lines) }
    let(:stored) { FormularField.find(field.id) }

    it "takes every line as one choice, commas included, without empty or repeated lines" do
      expect(stored.choices).to eq ["Aufbau, Abbau und Transport", "Kuchenverkauf"]
      expect(stored.options["choices"]).to eq ["Aufbau, Abbau und Transport", "Kuchenverkauf"]
    end

    it "keeps the comma-separated text for clients that still read it" do
      expect(stored.options["drop_down_options"]).to eq "Aufbau, Abbau und Transport, Kuchenverkauf"
    end

    it "shows the choices of a field one per line again" do
      expect(stored.choices_text).to eq "Aufbau, Abbau und Transport\nKuchenverkauf"
    end

    it "keeps the list when the field is saved again with its settings loaded" do
      stored.set_custom_attributes
      stored.update!(required: true)

      expect(FormularField.find(field.id).choices).to eq ["Aufbau, Abbau und Transport", "Kuchenverkauf"]
    end

    it "works for a dropdown as well" do
      dropdown = formular.formular_fields.create!(name: "Ort", kind: "dropdown",
                                                  choices_text: "Nord, Mitte\nSüd")

      expect(FormularField.find(dropdown.id).choices).to eq ["Nord, Mitte", "Süd"]
    end

    it "stores no choices for a field type without choices" do
      text = formular.formular_fields.create!(name: "Notiz", kind: "textarea", choices_text: "")

      expect(FormularField.find(text.id).options).not_to include("choices", "drop_down_options")
    end
  end

  describe "a field saved before choices were entered one per line" do
    let(:field) do
      formular.formular_fields.create!(name: "Ort", kind: "dropdown").tap do |dropdown|
        dropdown.update_column(:options, { "drop_down_options" => "Nord, Süd , Mitte" })
      end
    end
    let(:stored) { FormularField.find(field.id) }

    it "still reads its comma-separated choices" do
      expect(stored.choices).to eq %w[Nord Süd Mitte]
    end

    it "shows them one per line to the form builder and saves the same choices as a list" do
      expect(stored.choices_text).to eq "Nord\nSüd\nMitte"

      stored.update!(choices_text: stored.choices_text)

      expect(FormularField.find(field.id).options).to include("choices" => %w[Nord Süd Mitte],
                                                              "drop_down_options" => "Nord, Süd, Mitte")
    end

    it "follows a writer that sets a new comma-separated list" do
      stored.update!(choices_text: "Nord, Mitte\nSüd")

      changed = FormularField.find(field.id)
      changed.set_custom_attributes
      changed.update!(drop_down_options: "Ost, West")

      expect(FormularField.find(field.id).choices).to eq %w[Ost West]
    end
  end
end

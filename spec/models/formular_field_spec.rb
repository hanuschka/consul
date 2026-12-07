require "rails_helper"

describe FormularField do
  let(:formular) { create(:formular_phase).formular }

  it "offers exactly the field types of the form builder" do
    expect(FormularField::KINDS).to eq %w[string textarea email date dropdown image document description]

    FormularField::KINDS.each do |kind|
      expect(formular.formular_fields.build(name: "Feld", kind: kind)).to be_valid
    end
  end

  it "rejects any other field type" do
    expect(formular.formular_fields.build(name: "Feld", kind: "checkbox")).not_to be_valid
  end
end

require "rails_helper"

describe FormularField do
  let(:formular) { create(:formular_phase).formular }

  def field(kind, options)
    formular.formular_fields.create!(name: "Feld", kind: kind, options: options).reload
  end

  it "keeps the confirmation mail an e-mail field is created with" do
    options = field("email", { "email_for_confirmation" => "1", "email_subject" => "Danke" }).options

    expect(options).to include("email_for_confirmation" => "1", "email_subject" => "Danke")
  end

  it "sets the options of a field that is created without any" do
    expect(field("string", {}).options).to be_present
  end
end

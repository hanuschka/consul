require "rails_helper"

describe CsvServices::FormularAnswersExporter, "with image fields" do
  let(:formular) { ProjektPhase::FormularPhase.create!(projekt: create(:projekt)).formular }
  let!(:image_field) { formular.formular_fields.create!(name: "Foto", kind: "image") }
  let!(:other_image_field) { formular.formular_fields.create!(name: "Skizze", kind: "image") }
  let!(:answer) { formular.formular_answers.create!(answers: {}) }
  let(:blob_path) { %r{/rails/active_storage/blobs/.+/clippy\.jpg\?disposition=inline} }

  def add_image(field, title)
    create(:formular_answer_image, formular_answer: answer, formular_field_key: field.key, title: title)
  end

  def export(*args)
    CSV.parse(described_class.call(formular, *args), col_sep: ";", headers: true).first
  end

  it "puts the path of the image into the cell of its field only" do
    add_image(image_field, "Vorne")

    row = export

    expect(row["Foto"]).to match(%r{\A#{blob_path.source}\z})
    expect(row["Skizze"]).to be_blank
  end

  it "puts the images of one field into one cell, one under the other" do
    add_image(image_field, "Vorne")
    add_image(image_field, "Hinten")

    expect(export["Foto"].split("\n").size).to eq 2
  end

  it "puts the host in front of the path when it is given" do
    add_image(image_field, "Vorne")

    expect(export("https://beteiligung.example.org")["Foto"])
      .to match(%r{\Ahttps://beteiligung\.example\.org#{blob_path.source}\z})
  end
end

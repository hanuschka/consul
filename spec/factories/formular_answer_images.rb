FactoryBot.define do
  factory :formular_answer_image do
    title { "Foto" }
    formular_field_key { "foto" }
    attachment { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/clippy.jpg"), "image/jpeg") }
  end
end

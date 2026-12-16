FactoryBot.define do
  factory :own_sdg_goal, class: "SDG::Goal" do
    own { true }
    sequence(:short_code) { |n| "G#{n}" }
    sequence(:own_title) { |n| "Own goal #{n}" }
    icon { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/clippy.png"), "image/png") }
  end
end

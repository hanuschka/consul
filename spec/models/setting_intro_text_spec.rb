require "rails_helper"

describe Setting do
  describe "intro texts of the administration areas" do
    let(:intro) { Setting.find_or_create_by!(key: "adm.offers.intro_text") }

    it "accepts up to 350 characters" do
      intro.value = "a" * 350

      expect(intro).to be_valid
      expect(intro.max_length).to eq 350
    end

    it "rejects longer texts" do
      intro.value = "a" * 351

      expect(intro).not_to be_valid
    end

    it "accepts an empty text" do
      intro.value = nil

      expect(intro).to be_valid
    end

    it "leaves other settings without a limit" do
      setting = Setting.find_or_create_by!(key: "offers.feature_name")
      setting.value = "a" * 400

      expect(setting).to be_valid
      expect(setting.max_length).to be_nil
    end
  end
end

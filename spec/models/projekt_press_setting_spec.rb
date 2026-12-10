require "rails_helper"

# Storage of the „Presse & Veröffentlichung“ tab: the phase selection, the
# editable press content (headline, Dank, one to four key figures, next
# steps) and the drafted texts.
describe ProjektPressSetting do
  let(:projekt) { create(:projekt) }

  def build_setting(content = {}, attributes = {})
    described_class.new(attributes.merge(projekt: projekt, content: content))
  end

  it "keeps the platform's limits" do
    expect(described_class::LIMITS).to eq(
      "headline" => 40, "dank" => 80, "value" => 10, "label" => 70, "naechste_schritte" => 240
    )
    expect(described_class::MAX_FIGURES).to eq(4)
  end

  it "is valid with an empty content" do
    expect(build_setting).to be_valid
  end

  describe "limits per field" do
    %w[headline dank naechste_schritte].each do |field|
      it "accepts #{field} at its limit and refuses one character more" do
        limit = described_class::LIMITS.fetch(field)

        expect(build_setting(field => "a" * limit)).to be_valid
        expect(build_setting(field => "a" * (limit + 1))).not_to be_valid
      end
    end

    it "refuses a value of 11 characters and a label of 71 characters" do
      expect(build_setting("kennzahlen" => [{ "value" => "1" * 10, "label" => "b" * 70 }])).to be_valid
      expect(build_setting("kennzahlen" => [{ "value" => "1" * 11, "label" => "ok" }])).not_to be_valid
      expect(build_setting("kennzahlen" => [{ "value" => "1", "label" => "b" * 71 }])).not_to be_valid
    end

    it "names the field in German" do
      setting = build_setting("headline" => "a" * 41)

      I18n.with_locale(:de) { setting.valid? }

      expect(setting.errors.full_messages.join).to include("Überschrift", "40")
    end

    it "raises RecordInvalid on save!" do
      expect { build_setting("dank" => "a" * 81).save! }.to raise_error(ActiveRecord::RecordInvalid)
    end
  end

  describe "figures" do
    it "accepts four and refuses five" do
      figures = Array.new(4) { |index| { "value" => index.to_s, "label" => "Zahl #{index}" } }

      expect(build_setting("kennzahlen" => figures)).to be_valid
      expect(build_setting("kennzahlen" => figures + [{ "value" => "9", "label" => "Zu viel" }])).not_to be_valid
    end

    it "drops figures with neither value nor label on save and keeps the rest in order" do
      setting = build_setting("kennzahlen" => [
        { "value" => "12", "label" => "Vorschläge" }, { "value" => " ", "label" => "" },
        { "value" => "", "label" => "nur Text" }, { "value" => "", "label" => "" }
      ])

      setting.save!

      expect(setting.reload.content["kennzahlen"]).to eq(
        [{ "value" => "12", "label" => "Vorschläge" }, { "value" => "", "label" => "nur Text" }]
      )
    end

    it "does not count the dropped blank rows against the maximum" do
      figures = Array.new(4) { |index| { "value" => index.to_s, "label" => "Zahl" } } + Array.new(3) { { "value" => "", "label" => "" } }

      expect(build_setting("kennzahlen" => figures)).to be_valid
    end
  end

  describe "content normalisation" do
    it "keeps only the known keys, as stripped strings" do
      setting = build_setting("headline" => "  Titel  ", "naechste_schritte" => "Im Frühjahr", "unknown" => "x")

      setting.save!

      expect(setting.reload.content).to eq("headline" => "Titel", "naechste_schritte" => "Im Frühjahr")
    end

    it "accepts symbol keys" do
      setting = build_setting(headline: "Titel", kennzahlen: [{ value: "5", label: "Stimmen" }])

      setting.save!

      expect(setting.reload.content).to eq(
        "headline" => "Titel", "kennzahlen" => [{ "value" => "5", "label" => "Stimmen" }]
      )
    end

    it "treats a content that is not a hash as empty" do
      setting = build_setting
      setting.content = "text"

      expect(setting).to be_valid
      expect(setting.content).to eq({})
    end
  end

  describe "phase_ids" do
    it "stays nil for every evaluable phase" do
      expect(build_setting.phase_ids).to be_nil
    end

    it "refuses an empty list, which would mean no phase at all" do
      setting = build_setting({}, phase_ids: [])

      expect(setting).not_to be_valid
      expect(setting.errors[:phase_ids]).to be_present
      expect { setting.save! }.to raise_error(ActiveRecord::RecordInvalid)
    end

    it "refuses an update to an empty list" do
      setting = described_class.create!(projekt: projekt, phase_ids: [3])

      expect(setting.update(phase_ids: [])).to be(false)
      expect(setting.reload.phase_ids).to eq([3])
    end

    it "accepts nil again after a selection" do
      setting = described_class.create!(projekt: projekt, phase_ids: [3])

      expect(setting.update(phase_ids: nil)).to be(true)
      expect(setting.reload.phase_ids).to be_nil
    end

    it "is stored as unique integers" do
      setting = build_setting({}, phase_ids: ["3", 3, "5"])

      setting.save!

      expect(setting.reload.phase_ids).to eq([3, 5])
    end
  end

  it "is unique per projekt" do
    described_class.create!(projekt: projekt)

    duplicate = described_class.new(projekt: projekt)

    expect(duplicate).not_to be_valid
    expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "is destroyed with its projekt" do
    described_class.create!(projekt: projekt)

    expect { projekt.destroy! }.to change(described_class, :count).by(-1)
  end

  describe ".for" do
    it "builds an unsaved setting for a projekt without one" do
      setting = described_class.for(projekt)

      expect(setting).to be_new_record
      expect(setting.projekt).to eq(projekt)
    end

    it "finds the existing setting" do
      existing = described_class.create!(projekt: projekt, content: { "headline" => "Titel" })

      expect(described_class.for(projekt)).to eq(existing)
    end
  end

  describe "#saved_content?" do
    it "is false for an empty content and true once content is stored" do
      expect(described_class.for(projekt).saved_content?).to be(false)

      described_class.create!(projekt: projekt, content: { "headline" => "Titel" })

      expect(described_class.for(projekt).saved_content?).to be(true)
    end
  end

  it "stores the texts as a hash that defaults to empty" do
    expect(described_class.create!(projekt: projekt).texts).to eq({})
  end
end

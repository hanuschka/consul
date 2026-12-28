require "rails_helper"

# How the projekt page shows the survey of a Mitmachbox phase: the view it
# opens with and the street behind the board.
describe ProjektPhase::MitmachboxPhase, "scene settings" do
  let(:phase) { create(:mitmachbox_phase) }

  def set(key, value)
    phase.settings.find_by!(key: key).update!(value: value)
    fresh
  end

  # The phase remembers its settings for the request it lives in.
  def fresh
    described_class.find(phase.id)
  end

  def attach(content_type:, bytes: 10)
    phase.scene_backdrop_image.attach(io: StringIO.new("x" * bytes), filename: "foto",
                                      content_type: content_type, identify: false)
  end

  describe "#start_view" do
    it "is the board with the box by default" do
      expect(phase.start_view).to eq("tafel")
    end

    it "is the form where the phase is set so" do
      expect(set(described_class::START_VIEW_KEY, "formular").start_view).to eq("formular")
    end

    it "falls back to the board for an unknown value or a phase without the setting" do
      expect(set(described_class::START_VIEW_KEY, "karte").start_view).to eq("tafel")

      phase.settings.where(key: described_class::START_VIEW_KEY).delete_all
      expect(fresh.start_view).to eq("tafel")
    end
  end

  describe "#scene_backdrop" do
    it "is the market square by default" do
      expect(phase.scene_backdrop).to eq("marktplatz")
    end

    it "is one of the three streets" do
      expect(set(described_class::SCENE_BACKDROP_KEY, "park").scene_backdrop).to eq("park")
      expect(set(described_class::SCENE_BACKDROP_KEY, "../secrets").scene_backdrop).to eq("marktplatz")
    end

    it "has a picture for each street" do
      described_class::SCENE_BACKDROPS.each do |name|
        expect(Rails.root.join("app/assets/images/mitmachbox/backdrops/#{name}.webp")).to exist
      end
    end
  end

  describe "the own backdrop photo" do
    it "takes a JPEG, PNG or WebP" do
      %w[image/jpeg image/png image/webp].each do |content_type|
        attach(content_type: content_type)

        expect(phase).to be_valid
      end
    end

    it "refuses another file type" do
      attach(content_type: "image/svg+xml")

      expect(phase).not_to be_valid
      expect(phase.errors[:scene_backdrop_image])
        .to eq([I18n.t("adm.projekts.phases.mitmachbox_scene.image_type")])
    end

    it "refuses a photo over 3 MB" do
      attach(content_type: "image/jpeg", bytes: 3.megabytes + 1)

      expect(phase).not_to be_valid
      expect(phase.errors[:scene_backdrop_image])
        .to eq([I18n.t("adm.projekts.phases.mitmachbox_scene.image_size", megabytes: 3)])
    end
  end
end

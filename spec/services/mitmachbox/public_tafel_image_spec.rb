require "rails_helper"

describe Mitmachbox::PublicTafelImage do
  let(:geometry) { Mitmachbox::PublicTafelService::GEOMETRY }
  let(:layers) { [{ "name" => "tafel", "bleed" => true }] }
  let(:tafel) { { "project_id" => 3, "version" => "abc", "layers" => layers, "geometry" => geometry } }

  let(:projects) { instance_double(Mitmachbox::Resources::Projects) }
  let(:dauertafel) { instance_double(Mitmachbox::Resources::Dauertafel) }
  let(:client) { instance_double(Mitmachbox::Client, projects: projects, dauertafel: dauertafel) }

  before do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
  end

  # A PNG of one colour with a red rim as wide as the print bleed, a pixel per
  # millimetre.
  def sheet(width, height, color, rim: 3)
    MiniMagick::Tool::Convert.new do |convert|
      convert.size("#{width}x#{height}")
      convert << "xc:red"
      convert.fill(color)
      convert.draw("rectangle #{rim},#{rim} #{width - rim - 1},#{height - rim - 1}")
      convert << "png:-"
    end
  end

  def picture
    MiniMagick::Image.read(Mitmachbox::PublicTafelImage.call(tafel))
  end

  def color_at(image, x, y)
    red, green, blue = image.get_pixels[y][x]

    if red > 200 && green < 80 && blue < 80 then :red
    elsif blue > 200 && red < 80 then :blue
    elsif green > 100 && red < 80 && blue < 80 then :green
    elsif red > 200 && green > 200 && blue > 200 then :white
    else [red, green, blue]
    end
  end

  it "cuts the print bleed off a generated board and answers with a JPEG" do
    allow(projects).to receive(:tafel_png).with(3).and_return(sheet(426, 600, "blue"))

    image = picture

    expect(image.type).to eq("JPEG")
    expect([image.width, image.height]).to eq([420, 594])
    expect([color_at(image, 1, 1), color_at(image, 418, 592), color_at(image, 210, 300)]).to eq([:blue] * 3)
  end

  it "keeps an uploaded board whole and makes a large one smaller" do
    layers.first["bleed"] = false
    allow(projects).to receive(:tafel_png).with(3).and_return(sheet(2400, 3394, "blue"))

    image = picture

    expect(image.width).to eq(1200)
    expect(image.height).to be_within(1).of(1697)
    expect(color_at(image, 0, 0)).to eq(:red)
  end

  context "with a foil project" do
    let(:layers) { [{ "name" => "plate", "bleed" => true }, { "name" => "foil", "bleed" => true }] }

    it "lays the foil, cut at its trim, on the plate's exchange field" do
      allow(dauertafel).to receive(:plate_png).and_return(sheet(426, 600, "blue"))
      allow(projects).to receive(:foil_png).with(3).and_return(sheet(386, 286, "green"))

      image = picture

      expect([image.width, image.height]).to eq([420, 594])
      # The field: 380 x 280 at 20 / 65.
      expect([color_at(image, 23, 68), color_at(image, 396, 341), color_at(image, 210, 200)])
        .to eq([:green] * 3)
      expect([color_at(image, 10, 200), color_at(image, 410, 200), color_at(image, 210, 55),
              color_at(image, 210, 355)]).to eq([:blue] * 4)
    end
  end

  it "asks the platform for a board once per version" do
    allow(projects).to receive(:tafel_png).and_return(sheet(426, 600, "blue"))

    first = Mitmachbox::PublicTafelImage.call(tafel)
    second = Mitmachbox::PublicTafelImage.call(tafel)
    Mitmachbox::PublicTafelImage.call(tafel.merge("version" => "def"))

    expect(second).to eq(first)
    expect(projects).to have_received(:tafel_png).twice
  end

  it "has no picture, and waits a minute, where the platform gives none" do
    allow(projects).to receive(:tafel_png).and_raise(Mitmachbox::NotFoundError.new(http_status: 404))

    travel_to(Time.zone.local(2026, 12, 10, 12, 0)) do
      expect(Mitmachbox::PublicTafelImage.call(tafel)).to be_nil
      expect(Mitmachbox::PublicTafelImage.call(tafel)).to be_nil
    end
    expect(projects).to have_received(:tafel_png).once

    travel_to(Time.zone.local(2026, 12, 10, 12, 2)) { Mitmachbox::PublicTafelImage.call(tafel) }
    expect(projects).to have_received(:tafel_png).twice
  end

  it "has no picture where the platform sends something that is no image" do
    allow(projects).to receive(:tafel_png).and_return("<html>Gateway timeout</html>")

    expect(Mitmachbox::PublicTafelImage.call(tafel)).to be_nil
  end

  it "has no picture without a board" do
    expect(Mitmachbox::PublicTafelImage.call(nil)).to be_nil
    expect(Mitmachbox::PublicTafelImage.call(tafel.merge("layers" => []))).to be_nil
    expect(Mitmachbox::Client).not_to have_received(:new)
  end

  describe ".available_for?" do
    let(:projekt_phase) { create(:mitmachbox_phase) }

    it "is true for a phase with a survey on a set up platform" do
      allow(Mitmachbox).to receive(:configured?).and_return(true)

      expect(Mitmachbox::PublicTafelImage.available_for?(projekt_phase)).to be true
    end

    it "is false without a platform or without a survey" do
      allow(Mitmachbox).to receive(:configured?).and_return(false)
      expect(Mitmachbox::PublicTafelImage.available_for?(projekt_phase)).to be false

      allow(Mitmachbox).to receive(:configured?).and_return(true)
      projekt_phase.update_column(:mitmachbox_survey_id, nil)
      expect(Mitmachbox::PublicTafelImage.available_for?(projekt_phase)).to be false
    end
  end
end

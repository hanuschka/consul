require "rails_helper"

describe "The board picture of a Mitmachbox phase", type: :request do
  let(:projekt) { create(:projekt) }
  let(:projekt_phase) { create(:mitmachbox_phase, projekt: projekt, active: true) }
  let(:tafel) do
    { "project_id" => 3, "version" => "abc", "layers" => [{ "name" => "tafel", "bleed" => true }],
      "geometry" => Mitmachbox::PublicTafelService::GEOMETRY }
  end

  before do
    allow(Mitmachbox::PublicTafelService).to receive(:call).and_return(tafel)
    allow(Mitmachbox::PublicTafelImage).to receive(:call).and_return("JPEG bytes")
  end

  def picture(headers = {})
    get mitmachbox_tafel_image_projekt_phase_path(projekt_phase), headers: headers
  end

  it "sends the picture to everyone who may see the projekt" do
    picture

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("image/jpeg")
    expect(response.body).to eq("JPEG bytes")
    expect(response.headers["Cache-Control"]).to include("max-age=60")
    expect(Mitmachbox::PublicTafelImage).to have_received(:call).with(tafel)
  end

  it "answers a browser that has the board's current picture without making it again" do
    picture
    picture("If-None-Match" => response.headers["ETag"])

    expect(response).to have_http_status(:not_modified)
    expect(Mitmachbox::PublicTafelImage).to have_received(:call).once
  end

  it "sends the new picture once the board has changed" do
    picture
    etag = response.headers["ETag"]
    tafel["version"] = "def"
    picture("If-None-Match" => etag)

    expect(response).to have_http_status(:ok)
  end

  it "answers empty where the project has no board yet or the platform is away" do
    allow(Mitmachbox::PublicTafelService).to receive(:call).and_return(nil)
    picture
    expect(response).to have_http_status(:no_content)

    allow(Mitmachbox::PublicTafelService).to receive(:call).and_return(tafel)
    allow(Mitmachbox::PublicTafelImage).to receive(:call).and_return(nil)
    picture
    expect(response).to have_http_status(:no_content)
  end

  it "is not found for a phase that is no Mitmachbox phase or does not exist" do
    get mitmachbox_tafel_image_projekt_phase_path(create(:projekt_phase, projekt: projekt))
    expect(response).to have_http_status(:not_found)

    get mitmachbox_tafel_image_projekt_phase_path(id: 0)
    expect(response).to have_http_status(:not_found)
  end

  context "with a projekt the visitor may not see" do
    before { allow_any_instance_of(Projekt).to receive(:visible_for?).and_return(false) }

    it "is not found, and the platform is not asked" do
      picture

      expect(response).to have_http_status(:not_found)
      expect(Mitmachbox::PublicTafelService).not_to have_received(:call)
    end

    it "sends the picture to someone who manages the phase" do
      allow_any_instance_of(ProjektPhase::MitmachboxPhase).to receive(:managed_by?).and_return(true)

      picture

      expect(response).to have_http_status(:ok)
    end
  end
end

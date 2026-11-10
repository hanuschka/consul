require "rails_helper"

describe Mitmachbox::TafelDefaults do
  let(:projekt) { create(:projekt, name: "Bibliothek") }
  let(:phase) { create(:mitmachbox_phase, projekt: projekt) }
  let(:projects) { instance_double(Mitmachbox::Resources::Projects) }
  let(:client) { instance_double(Mitmachbox::Client, projects: projects) }
  let(:assets) { [] }
  let(:uploads) { [] }
  let(:updates) { [] }
  let(:project) do
    { "id" => 42, "content" => {}, "tafel_source" => "design", "assets" => [], "design" => nil,
      "content_limits" => { "platform_header" => 40, "headline" => 60, "thema" => 320,
                            "online_hinweis" => 180, "printed_url" => 60 } }
  end

  before do
    set_setting("url", "https://beteiligung.example.de")
    set_setting("org_name", "Stadt Beispiel")
    projekt.page.update!(slug: "bibliothek")

    allow(projects).to receive(:update) do |_id, attributes|
      updates << attributes
      {}
    end
    allow(projects).to receive(:upload_asset) do |_id, io:, filename:, content_type:|
      uploads << { filename: filename, content_type: content_type, bytes: io.read }
      assets << { "id" => 100 + assets.size, "filename" => filename }
      { "assets" => assets.dup }
    end
  end

  def apply(project_json = project)
    described_class.call(projekt_phase: phase, project: project_json, client: client)
  end

  def sent
    expect(updates.size).to eq 1
    updates.first
  end

  def attach_header_image
    blob = ActiveStorage::Blob.create_and_upload!(
      io: file_fixture("clippy.jpg").open, filename: "header.jpg", content_type: "image/jpeg"
    )
    image = Image.new(user: create(:user), imageable: projekt.page, title: "Header")
    image.save!(validate: false)
    ActiveStorage::Attachment.create!(record: image, name: "attachment", blob: blob)
  end

  def attach_logo
    logo = SiteCustomization::Image.find_or_initialize_by(name: "logo_header")
    logo.image.attach(io: file_fixture("logo_header.png").open, filename: "logo_header.png", content_type: "image/png")
    logo.save!
  end

  describe "skipping" do
    it "skips when the board already has a text" do
      project["content"] = { "headline" => "Schon da" }

      expect(apply).to eq :skipped
      expect(projects).not_to have_received(:update)
      expect(projects).not_to have_received(:upload_asset)
    end

    it "skips when only a leitfrage is there" do
      project["content"] = { "leitfragen" => ["Was fehlt?"] }

      expect(apply).to eq :skipped
    end

    it "does not count blank texts as content" do
      project["content"] = { "headline" => " ", "leitfragen" => [] }

      expect(apply).to eq :applied
    end

    it "skips when the board comes from an upload" do
      project["tafel_source"] = "upload"

      expect(apply).to eq :skipped
      expect(projects).not_to have_received(:update)
    end

    it "skips for a foil project" do
      project["tafel_source"] = "foil"

      expect(apply).to eq :skipped
    end
  end

  describe "colour" do
    before { set_setting("brand_color", "#112233") }

    it "prefers the projekt colour" do
      projekt.update!(color: "#aa0000")
      projekt.page.update!(brand_color: "#00aa00")

      apply

      expect(sent[:brand_colors]).to eq(primary: "#aa0000")
    end

    it "falls back to the page colour" do
      projekt.page.update!(brand_color: "#00aa00")

      apply

      expect(sent[:brand_colors]).to eq(primary: "#00aa00")
    end

    it "falls back to the instance brand colour" do
      apply

      expect(sent[:brand_colors]).to eq(primary: "#112233")
    end

    it "expands a short hex" do
      projekt.page.update!(brand_color: "#0af")

      apply

      expect(sent[:brand_colors]).to eq(primary: "#00aaff")
    end

    it "skips an invalid value and takes the next one" do
      projekt.update_column(:color, "red")
      projekt.page.update!(brand_color: "#gggggg")

      apply

      expect(sent[:brand_colors]).to eq(primary: "#112233")
    end

    it "ignores a hex with an alpha channel" do
      projekt.page.update!(brand_color: "#11223344")
      set_setting("brand_color", "")

      apply

      expect(sent).not_to have_key(:brand_colors)
    end

    it "sends no brand colours when none is valid" do
      set_setting("brand_color", "")

      apply

      expect(sent).not_to have_key(:brand_colors)
    end
  end

  describe "texts" do
    it "fills the content from the project page" do
      projekt.page.update!(subtitle: "<p>Was soll die <b>Bibliothek</b><br>bieten?</p>")

      expect(apply).to eq :applied

      expect(sent[:content]).to eq(
        platform_header: "Stadt Beispiel",
        headline: projekt.title,
        thema: "Was soll die Bibliothek bieten?",
        online_hinweis: "Sie können auch online mitmachen.",
        printed_url: "beteiligung.example.de/bibliothek"
      )
      expect(sent[:style_direction]).to eq "klar"
    end

    it "leaves the thema blank without a subtitle" do
      projekt.page.update!(subtitle: "<p> </p>")

      apply

      expect(sent[:content][:thema].to_s).to eq ""
    end

    it "cuts at a word boundary without an ellipsis" do
      projekt.page.update!(subtitle: "alpha beta gamma delta")
      project["content_limits"]["thema"] = 13

      apply

      expect(sent[:content][:thema]).to eq "alpha beta"
    end

    it "keeps a text that fits the limit exactly" do
      projekt.page.update!(subtitle: "alpha beta")
      project["content_limits"]["thema"] = 10

      apply

      expect(sent[:content][:thema]).to eq "alpha beta"
    end

    it "cuts the organisation name and the title to their limits" do
      set_setting("org_name", "Stadtverwaltung der Beispielstadt am Fluss")
      projekt.page.update!(title: "Ein sehr langer Projektname, der nicht auf die Tafel passt")
      project["content_limits"].merge!("platform_header" => 20, "headline" => 20)

      apply

      expect(sent[:content][:platform_header]).to eq "Stadtverwaltung der"
      expect(sent[:content][:headline]).to eq "Ein sehr langer"
    end

    it "uses the plan caps when the platform sends no limits" do
      set_setting("org_name", "wort " * 30)
      project.delete("content_limits")

      apply

      expect(sent[:content][:platform_header].length).to be <= 40
      expect(sent[:content][:platform_header]).to end_with "wort"
    end

    it "omits the printed url when it is longer than 60 characters" do
      projekt.page.update!(slug: "ein-sehr-langer-projektname-der-die-url-ueber-die-grenze-schiebt")

      apply

      expect(sent[:content]).not_to have_key(:printed_url)
    end

    it "omits the printed url without an instance url" do
      set_setting("url", "")

      apply

      expect(sent[:content]).not_to have_key(:printed_url)
    end
  end

  describe "images" do
    it "uploads nothing and still applies when there is no header image and no logo" do
      expect(apply).to eq :applied

      expect(projects).not_to have_received(:upload_asset)
      expect(sent[:design]).to eq(template: "klar")
    end

    it "uploads the header image and the logo and sets the logo on the design" do
      attach_header_image
      attach_logo

      expect(apply).to eq :applied

      expect(uploads.map { |upload| upload[:content_type] }).to eq %w[image/jpeg image/png]
      expect(uploads.first[:filename]).to end_with ".jpg"
      expect(uploads.first[:bytes]).not_to be_empty
      expect(uploads.last[:filename]).to eq "logo_header.png"
      expect(uploads.last[:bytes]).to eq SiteCustomization::Image.find_by(name: "logo_header").image.download
      expect(sent[:design]).to eq(template: "klar", logo_asset_id: 101)
    end

    it "does not set a picture on the design, whatever was uploaded" do
      attach_header_image

      apply

      expect(uploads.size).to eq 1
      expect(sent[:design]).to eq(template: "klar")
    end

    it "finds the new asset by id even when the filename was already there" do
      attach_logo
      project["assets"] = [{ "id" => 5, "filename" => "logo_header.png" }]
      assets << { "id" => 5, "filename" => "logo_header.png" }

      apply

      expect(sent[:design]).to eq(template: "klar", logo_asset_id: 101)
    end

    it "applies without the logo when its upload is refused" do
      attach_logo
      allow(projects).to receive(:upload_asset).and_raise(Mitmachbox::ValidationError.new(http_status: 422))

      expect(apply).to eq :applied
      expect(sent[:design]).to eq(template: "klar")
    end
  end

  it "sends only keys the platform lets the integration change" do
    attach_header_image
    attach_logo
    projekt.update!(color: "#aa0000")

    apply

    expect(sent.keys.map(&:to_s) - Mitmachbox::Resources::Projects::UPDATABLE_KEYS).to be_empty
    expect(sent[:content].keys.map(&:to_s)).to all(
      satisfy { |key| %w[platform_header headline leitfragen thema online_hinweis printed_url dauer_minuten].include?(key) }
    )
  end
end

require "rails_helper"

describe Projekts::Exporting::SanitizeBundle do
  def sanitize(bundle)
    described_class.call(bundle: bundle)
  end

  it "drops files and references that only exist on this instance, wherever they sit" do
    bundle = {
      "format_version" => 1,
      "projekt" => { "model" => "Projekt", "attributes" => {}, "attachments" => { "images" => [1] } },
      "admin_images" => [{ "blob_id" => 1 }],
      "phases" => [{ "model" => "ProjektPhase", "attributes" => {}, "documents" => [2],
                     "local_references" => { "geozone_ids" => [3] } }]
    }

    result = sanitize(bundle)

    expect(result).not_to include("admin_images")
    expect(result["projekt"]).not_to include("attachments")
    expect(result["phases"].first).not_to include("documents", "local_references")
    expect(result["format_version"]).to eq 1
  end

  it "drops integer ids and polymorphic types but keeps ids that name something outside the platform" do
    milestone = sanitize("model" => "Milestone",
                         "attributes" => { "milestoneable_type" => "ProjektPhase", "milestoneable_id" => 7,
                                           "status_id" => 2, "publication_date" => "2027-01-01" })
    livestream = sanitize("model" => "ProjektLivestream",
                          "attributes" => { "projekt_id" => 4, "external_id" => "yt-123", "title" => "Sitzung" })

    expect(milestone["attributes"]).to eq("publication_date" => "2027-01-01")
    expect(livestream["attributes"]).to eq("external_id" => "yt-123", "title" => "Sitzung")
  end

  it "rewrites stored files in attributes and in every translation" do
    result = sanitize("model" => "ProjektLivestream",
                      "attributes" => { "description" => '<img src="/uploads/a.jpg">' },
                      "translations" => { "de" => { "description" => '<img src="/uploads/b.jpg">' },
                                          "en" => { "description" => "<p>Plain</p>" } })

    expect(result.dig("attributes", "description")).to include("https://placehold.co/1200x500")
    expect(result.dig("translations", "de", "description")).to include("https://placehold.co/1200x500")
    expect(result.dig("translations", "en", "description")).to eq "<p>Plain</p>"
  end

  it "rewrites the Markdown body of a legislation text without touching the Markdown itself" do
    body = "> Quote <a href=\"/a\">x</a>\n![Plan](/uploads/a.png)"
    result = sanitize("model" => "Legislation::DraftVersion", "translations" => { "de" => { "body" => body }})

    expect(result.dig("translations", "de", "body"))
      .to eq "> Quote <a href=\"/a\">x</a>\n![Plan](https://placehold.co/1200x500)"
  end

  it "leaves the attributes of an unknown model as they are" do
    result = sanitize("model" => "NoSuchModel", "attributes" => { "owner_id" => 5 })

    expect(result["attributes"]).to eq("owner_id" => 5)
  end

  it "changes nothing on a bundle that was already sanitized" do
    projekt = create(:projekt)
    create(:proposal_phase, projekt: projekt)
    exported = JSON.parse(Projekts::SerializeForExport.call(source: projekt).to_json)

    expect(sanitize(exported)).to eq exported
  end
end

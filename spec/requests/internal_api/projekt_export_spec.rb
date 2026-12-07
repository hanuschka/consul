require "rails_helper"

describe "Projekt export in the internal API", type: :request do
  let(:internal_client) { InternalApiClient.create!(name: "demokratie.today") }
  let(:headers) { { "Authorization" => "Bearer #{internal_client.auth_token}" } }
  let(:projekt) { create(:projekt, name: "Radweg Nord") }

  it "refuses a projekt that is not on the global overview" do
    projekt.update_column(:on_dt_global_overview, false)

    get export_internal_api_projekt_path(projekt), headers: headers

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body).to eq("error" => "Projekt is not available for reuse")
  end

  it "exports a projekt on the global overview with its format version and origin" do
    projekt.update_column(:on_dt_global_overview, true)

    get export_internal_api_projekt_path(projekt), headers: headers

    export = response.parsed_body["export"]
    expect(response).to have_http_status(:ok)
    expect(export["format_version"]).to eq 1
    expect(export.dig("projekt", "attributes", "name")).to eq "Radweg Nord"
    expect(export["source"]).to include("projekt_id" => projekt.id, "page_slug" => projekt.page.slug)
    expect(export["source"]["exported_at"]).to be_present
  end

  it "exports no files and no references that only mean something on this instance" do
    projekt.update_column(:on_dt_global_overview, true)

    get export_internal_api_projekt_path(projekt), headers: headers

    export = response.parsed_body["export"]
    expect(export).not_to include("admin_images", "local_references")
    expect(export["projekt"]).not_to include("attachments")
    expect(export.dig("projekt", "attributes").keys.grep(/_id\z/)).to be_empty
  end

  it "rejects a request without a valid token" do
    projekt.update_column(:on_dt_global_overview, true)

    expect do
      get export_internal_api_projekt_path(projekt), headers: { "Authorization" => "Bearer wrong" }
    end.to raise_error(ActiveRecord::RecordNotFound)
  end

  describe "what puts a projekt on the global overview" do
    it "is the overview call, for active projekts shown on the overview page" do
      shown = create(:projekt, activated: true, show_in_overview_page: true)
      inactive = create(:projekt, activated: false, show_in_overview_page: true)
      hidden = create(:projekt, activated: true, show_in_overview_page: false)
      [shown, inactive, hidden].each { |record| record.update_column(:on_dt_global_overview, false) }

      get overview_internal_api_projekts_path, headers: headers

      expect(shown.reload.on_dt_global_overview).to be true
      expect(inactive.reload.on_dt_global_overview).to be false
      expect(hidden.reload.on_dt_global_overview).to be false
    end

    it "is kept once set, even after the projekt is deactivated" do
      projekt.update_columns(on_dt_global_overview: true, activated: false)

      get export_internal_api_projekt_path(projekt), headers: headers

      expect(response).to have_http_status(:ok)
    end
  end
end

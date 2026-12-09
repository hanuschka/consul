require "rails_helper"

describe "Adm pages without an id", type: :request do
  excluded = {
    "/adm/deficiency_reports/areas" => "routed, but there is no controller",
    "/adm/deficiency_reports/areas/new" => "routed, but there is no controller",
    "/adm/deficiency_reports/ai_settings" => "loads its form from the DT API",
    "/adm/masterportal_imports/collections" => "lookup endpoint that needs an endpoint_url",
    "/adm/masterportal_imports/status" => "status endpoint that needs a projekt_phase_id",
    "/adm/registered_address_streets/search" => "turbo stream search endpoint"
  }

  adm_paths = SmokePages.routed_get_paths.filter_map do |path, required_parts|
    path if required_parts.empty? && (path == "/adm" || path.start_with?("/adm/"))
  end.sort - excluded.keys

  include_context "with every process switched on"

  it "finds the adm pages from the routes" do
    expect(adm_paths).to include("/adm", "/adm/projekts", "/adm/projekts/list")
  end

  shared_examples "adm pages without a server error" do
    before { login_as(user) }

    adm_paths.each do |path|
      it "renders #{path}" do
        get path

        expect(response.status).to be < 500
      end
    end
  end

  context "as an administrator" do
    let(:user) { create(:administrator).user }

    include_examples "adm pages without a server error"
  end

  context "as a projekt manager who manages every projekt" do
    let(:user) { create(:projekt_manager, :manage_all).user }

    include_examples "adm pages without a server error"
  end
end

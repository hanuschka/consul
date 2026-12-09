require "rails_helper"

describe "Adm pages of a projekt with every phase type", type: :request do
  projekt_paths = SmokePages.routed_get_paths.filter_map do |path, required_parts|
    case required_parts
    when [:id] then path if path.start_with?("/adm/projekts/:id/")
    when [:projekt_id] then path if path.start_with?("/adm/projekts/:projekt_id/")
    end
  end.sort - ["/adm/projekts/:id/evaluation_pdf"]

  missing_tabs = { "DebatePhase" => ["settings"] }

  include_context "with every process switched on"
  include_context "with a projekt of every phase type"

  it "finds the projekt pages from the routes" do
    expect(projekt_paths).to include("/adm/projekts/:id/details", "/adm/projekts/:id/phases",
                                     "/adm/projekts/:projekt_id/phases/new")
  end

  it "gives every phase type its own tabs" do
    expect(phases.values).to all(satisfy { |phase| phase.admin_nav_bar_items.any? })
  end

  shared_examples "projekt pages without a server error" do
    before { login_as(user) }

    projekt_paths.each do |path|
      it "renders #{path}" do
        get path.sub(":projekt_id", projekt.id.to_s).sub(":id", projekt.id.to_s)

        expect(response.status).to be < 500
      end
    end

    SmokePages::PHASE_TYPES.each do |type|
      it "renders every tab of the #{type}" do
        phase = phases[type]

        failures = (phase.admin_nav_bar_items - missing_tabs.fetch(type, [])).filter_map do |item|
          get "/adm/projekts/phases/#{phase.id}/#{item}"
          "#{item}: status #{response.status}" if response.status >= 500
        rescue StandardError => e
          "#{item}: #{e.class}: #{e.message.lines.first&.strip}"
        end

        expect(failures).to be_empty
      end
    end
  end

  context "as an administrator" do
    let(:user) { create(:administrator).user }

    include_examples "projekt pages without a server error"
  end

  context "as a projekt manager who manages every projekt" do
    let(:user) { create(:projekt_manager, :manage_all).user }

    include_examples "projekt pages without a server error"
  end
end

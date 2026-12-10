require "rails_helper"

# These settings were shown in /adm but nothing read them. They are gone from
# the defaults, so the deploy removes their rows, and from the API and its docs.
describe "Settings without effect" do
  global_keys = %w[
    extended_feature.projekts_overview_page_navigation.show_index_order_all
    extended_feature.projekts_overview_page_navigation.show_index_order_underway
    extended_feature.projekts_overview_page_navigation.show_index_order_ongoing
    extended_feature.projekts_overview_page_navigation.show_index_order_upcoming
    extended_feature.projekts_overview_page_navigation.show_index_order_expired
    extended_feature.projekts_overview_page_navigation.show_index_order_individual_list
    extended_feature.projekts_overview_page_navigation.show_index_order_drafts
    extended_option.general.homepage_navigation_link_color
    extended_option.gdpr.devise_verification_token_validity_days
    ideas.admin_acceptance_required
  ]
  phase_keys = %w[feature.resource.results_enabled feature.resource.stats_enabled]

  it "are no longer global defaults" do
    expect(Setting.defaults.keys.map(&:to_s) & global_keys).to be_empty
  end

  it "are no longer phase defaults" do
    phase_default_keys = ProjektPhaseSetting.defaults.values.flat_map(&:keys).map(&:to_s)

    expect(phase_default_keys & phase_keys).to be_empty
  end

  it "cannot be set through the API" do
    expect(Setting::ConfigurableKeys.all.keys & global_keys).to be_empty
  end

  it "are not documented in the API docs" do
    swagger = Rails.root.join("public/api_docs/v1/swagger.yaml").read

    (global_keys + phase_keys).each do |key|
      expect(swagger).not_to include("#{key}:")
    end
  end

  it "keeps the settings that still have an effect" do
    expect(Setting.defaults.keys.map(&:to_s)).to include(
      "extended_feature.projekts_overview_page_navigation.show_in_navigation",
      "deficiency_reports.admin_acceptance_required"
    )
  end

  it "removes the rows on the next deploy" do
    Setting.find_or_create_by!(key: "ideas.admin_acceptance_required") { |setting| setting.value = "" }

    Setting.destroy_obsolete

    expect(Setting.find_by(key: "ideas.admin_acceptance_required")).to be_nil
  end
end

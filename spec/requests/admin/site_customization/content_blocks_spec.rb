require "rails_helper"

# The recommendations above the forms of the old design: no page shows them any more, and they
# are not brought back (Tobias, 06.12.2026). The backend no longer offers them for editing;
# their texts stay in the database.
describe "Admin content blocks", type: :request do
  before { login_as(create(:administrator).user) }

  def listed_keys
    Nokogiri::HTML(response.body).css("table tr[id^='site_customization_content_block'] td:nth-child(2)")
            .map { |cell| cell.text.strip }
  end

  it "does not list the recommendations above the forms" do
    SiteCustomization::ContentBlock::RETIRED_KEYS.each do |key|
      SiteCustomization::ContentBlock.custom_block_for(key).update!(body: "<p>Old</p>")
    end
    SiteCustomization::ContentBlock.custom_block_for("proposals_index_sidebar").update!(body: "<p>Shown</p>")

    get admin_site_customization_content_blocks_path

    expect(listed_keys).to include("proposals_index_sidebar")
    expect(listed_keys).not_to include(*SiteCustomization::ContentBlock::RETIRED_KEYS)
  end

  it "keeps the texts of the recommendations" do
    SiteCustomization::ContentBlock.custom_block_for("budget_investments_creation_recommendations")
                                   .update!(body: "<p>Old</p>")

    get admin_site_customization_content_blocks_path

    expect(SiteCustomization::ContentBlock.find_by(key: "budget_investments_creation_recommendations").body)
      .to eq("<p>Old</p>")
  end

  it "still lists the blocks without a key" do
    SiteCustomization::ContentBlock.create!(name: "top_links", locale: "de", body: "<p>Links</p>")

    get admin_site_customization_content_blocks_path

    expect(response.body).to include("top_links (de)")
  end
end

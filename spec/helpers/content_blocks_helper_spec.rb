require "rails_helper"

describe ContentBlocksHelper, type: :helper do
  before do
    allow(helper).to receive(:current_user).and_return(nil)
  end

  it "renders nothing for a blank block the viewer cannot edit" do
    expect(helper.render_custom_block("home_page_1")).to eq("")
  end

  it "shows visitors the styles a block copied in the studio kept on saving" do
    create(:site_customization_content_block, key: "home_page_1", body: copied_content_block_html)

    rendered = helper.render_custom_block("home_page_1")

    copied_content_block_styles.each do |declaration|
      expect(rendered).to include(declaration)
    end
  end
end

require "rails_helper"

describe ContentBlocksHelper, type: :helper do
  before do
    allow(helper).to receive(:current_user).and_return(nil)
  end

  it "renders nothing for a blank block the viewer cannot edit" do
    expect(helper.render_custom_block("home_page_1")).to eq("")
  end

  describe "image credit" do
    let(:image) { create(:admin_image, credits: "©Stadt Jena", width: 1200) }

    before do
      create(:site_customization_content_block,
             key: "home_page_1",
             body: "<p><img src=\"#{image.content_block_thumb_url}\" alt=\"Rathaus\"></p>")
    end

    it "is shown on the image of an instance-wide block" do
      rendered = Nokogiri::HTML::DocumentFragment.parse(helper.render_custom_block("home_page_1"))
      label = rendered.at_css("#home_page_1 .content-block-image-credit > .image-credit-label")

      prefix = I18n.t("components.shared.image_credit_component.prefix")

      expect(label.text.squish).to eq "#{prefix} ©Stadt Jena"
      expect(label.at_css(".show-for-sr")).to be_present
    end

    it "is shown to an editor in the block they edit inline" do
      allow(helper).to receive(:current_user).and_return(create(:administrator).user)

      rendered = Nokogiri::HTML::DocumentFragment.parse(helper.render_custom_block("home_page_1"))

      label = rendered.at_css(".js-site-content-block .content-block-image-credit > .image-credit-label")

      expect(label).to be_present
    end

    it "leaves a block alone whose image has no credit" do
      image.update!(credits: "")

      expect(helper.render_custom_block("home_page_1")).not_to include("image-credit")
    end
  end

  # The editor stores a non-breaking space as the entity, not as the character: a block an
  # editor emptied that way showed visitors an empty line below the link back.
  describe "a block that holds only non-breaking spaces" do
    ["&nbsp;", "<p>&nbsp;</p>", "<p>&#160;</p>", "<p>&#xA0; &nbsp;</p>", "<p> </p>"].each do |body|
      it "counts as empty: #{body}" do
        expect(helper.content_block_body_blank?(body)).to be true
      end
    end

    # Saving through the form turns the entity into the character; a block stored before or
    # past that keeps the entity, so the stored body is set here without saving.
    it "is not rendered for visitors" do
      block = build(:site_customization_content_block, key: "home_page_1", body: "<p>&nbsp;</p>")
      allow(SiteCustomization::ContentBlock).to receive(:custom_block_for)
                                            .with("home_page_1").and_return(block)

      expect(helper.render_custom_block("home_page_1")).to eq("")
    end

    it "still counts a text with a non-breaking space in it as content" do
      expect(helper.content_block_body_blank?("<p>Bahnhof&nbsp;Nord</p>")).to be false
    end
  end

  it "shows visitors the styles a block copied in the studio kept on saving" do
    create(:site_customization_content_block, key: "home_page_1", body: copied_content_block_html)

    rendered = helper.render_custom_block("home_page_1")

    copied_content_block_styles.each do |declaration|
      expect(rendered).to include(declaration)
    end
  end
end

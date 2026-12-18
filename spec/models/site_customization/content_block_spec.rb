require "rails_helper"

describe SiteCustomization::ContentBlock do
  describe "e-mail links in the body" do
    let(:projekt) { create(:projekt) }

    def create_block(body)
      SiteCustomization::ContentBlock.create!(
        name: "custom",
        key: "projekt_sidebar_#{projekt.id}",
        locale: I18n.default_locale,
        projekt: projekt,
        body: body
      )
    end

    it "stores a bare e-mail address link target as a mailto link" do
      block = create_block('<p><a href="info@example.org">info@example.org</a></p>')

      expect(block.reload.body).to include('href="mailto:info@example.org"')
    end

    it "does not flag the repaired link as stripped content" do
      block = create_block('<p><a href="info@example.org">info@example.org</a></p>')

      expect(block.body_stripped?).to be false
    end

    it "keeps web links unchanged" do
      block = create_block('<p><a href="https://example.org/kontakt" target="_blank">web</a></p>')

      expect(block.reload.body).to include('href="https://example.org/kontakt"')
    end
  end

  describe "saving a block copied in the studio" do
    let(:projekt) { create(:projekt) }

    def create_block(body)
      SiteCustomization::ContentBlock.create!(
        name: "custom",
        key: "projekt_sidebar_#{projekt.id}",
        locale: I18n.default_locale,
        projekt: projekt,
        body: body
      )
    end

    it "keeps its styles and does not report stripped content" do
      block = create_block(copied_content_block_html)

      expect(block.body_stripped?).to be false
      copied_content_block_styles.each do |declaration|
        expect(block.reload.body).to include(declaration)
      end
    end

    it "never stores the credit label the page shows on an image" do
      image = create(:admin_image, credits: "©Stadt Jena", width: 1200)
      body = "<p><img src=\"#{image.content_block_thumb_url}\"></p>"
      rendered = ContentBlocks::ImageCredits.apply(body) do |credits|
        "<span class=\"image-credit-label\">#{credits}</span>"
      end

      expect(rendered).to include("content-block-image-credit")

      block = create_block(rendered)

      expect(block.body_stripped?).to be false
      expect(block.reload.body).not_to include("image-credit")
      expect(block.body).not_to include("©Stadt Jena")
      expect(Nokogiri::HTML::DocumentFragment.parse(block.body).at_css("p > img")).to be_present
    end

    it "still removes event handlers and javascript links and reports them" do
      block = create_block(
        %(<p onclick="alert(1)">Text</p><a href="javascript:alert(1)" style="min-height: 44px">Link</a>)
      )

      expect(block.body_stripped?).to be true
      expect(block.reload.body).not_to include("onclick")
      expect(block.body).not_to include("javascript:")
      expect(block.body).to include("min-height:44px")
    end
  end
end

require "rails_helper"

describe SavedContentBlock do
  it "never stores the credit label the page shows on an image" do
    image = create(:admin_image, credits: "©Stadt Jena", width: 1200)
    body = "<p><img src=\"#{image.content_block_thumb_url}\"></p>"
    rendered = ContentBlocks::ImageCredits.apply(body) do |credits|
      "<span class=\"image-credit-label\">#{credits}</span>"
    end

    saved = create(:saved_content_block, content: rendered)

    expect(saved.content_stripped?).to be false
    expect(saved.reload.content).not_to include("image-credit")
    expect(Nokogiri::HTML::DocumentFragment.parse(saved.content).at_css("p > img")).to be_present
  end
end

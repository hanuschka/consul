require "rails_helper"

describe Shared::ResourceImageComponent, type: :component do
  let(:proposal) { create(:proposal) }

  it "shows the picture of the project where the entry has neither photo nor map" do
    render_inline(described_class.new(image_url: nil, resource: proposal, image_placeholder_icon_class: "fa-file",
                                      fallback_image_url: "/projekt.jpg", fallback_credits: "City archive"))

    expect(page).to have_css(".resource-image.-fallback img.resource-image--main[src='/projekt.jpg'][alt='']")
    expect(page).to have_css(".image-credit-label", text: "City archive")
    expect(page).not_to have_css(".resource-image--missing-image-placeholder")
  end

  it "keeps the pattern where there is no picture of the project either" do
    render_inline(described_class.new(image_url: nil, resource: proposal, image_placeholder_icon_class: "fa-file"))

    expect(page).to have_css(".resource-image .resource-image--missing-image-placeholder")
    expect(page).not_to have_css(".resource-image.-fallback")
  end

  it "prefers the crop of the map to the picture of the project" do
    map_location = create(:map_location, mappable: proposal)
    map_location.card_image.attach(io: File.open(file_fixture("clippy.jpg")), filename: "map.jpg",
                                   content_type: "image/jpeg")

    render_inline(described_class.new(image_url: nil, resource: proposal, image_placeholder_icon_class: "fa-file",
                                      map_image: map_location.card_image, fallback_image_url: "/projekt.jpg"))

    expect(page).to have_css(".resource-image.-map")
    expect(page).not_to have_css("img[src='/projekt.jpg']")
  end
end

require "rails_helper"

describe ProjektPointOfInterestCategory do
  let(:category) do
    ProjektPointOfInterestCategory.create!(
      projekt_phase: create(:point_of_interest_phase), name: "Wickelort", color: "#004a83", icon: "baby"
    )
  end

  def attach_svg(content)
    category.icon_image.attach(
      io: StringIO.new(content),
      filename: "icon.svg",
      content_type: "image/svg+xml"
    )
  end

  describe "SVG icon images attached from a downloaded file" do
    it "stores the SVG without its script" do
      attach_svg(file_fixture("poi_category_icon_unsafe.svg").read)

      stored_svg = category.reload.icon_image.download

      expect(stored_svg).to include("<circle")
      expect(stored_svg).not_to include("script")
    end

    it "refuses content that is not an SVG document" do
      attach_svg(%(<svg width="24" height="24"><circle r="10"/></svg>))

      expect(category.errors.details[:icon_image]).to include(error: :invalid_svg)
      expect(category.reload.icon_image).not_to be_attached
    end
  end
end

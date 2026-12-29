require "rails_helper"

describe Resources::ListItemComponent, type: :component do
  let(:poll) { create(:poll) }
  let(:credits) { "©name_stock.adobe.com" }

  before do
    image = poll.build_image(user: create(:user), credits: credits)
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)
    poll.reload
  end

  def render_tile(label_row: false)
    render_inline(described_class.new(title: poll.title, description: "", resource: poll)) do |c|
      c.with_image(image: poll.image, resource: poll)
      c.with_image_overlay_item { "Label" } if label_row
    end
  end

  it "puts the credit into the label row once when the tile has one" do
    render_tile(label_row: true)

    expect(page).to have_css(".image-credit-label", count: 1)
    expect(page).to have_css(".resource-item--image-overlay-item.-with-credit .image-credit-label", text: credits)
  end

  it "shows the credit on the image when the tile has no label row" do
    render_tile

    expect(page).to have_css(".resource-item--image-container > .image-credit-label", count: 1, text: credits)
  end

  it "renders no credit label for a concealed image" do
    poll.image.update_column(:concealed, true)

    render_tile

    expect(page).not_to have_css(".image-credit-label")
  end

  it "names the image once: the blurred copy behind it is decoration with an empty alt" do
    render_tile

    expect(page).to have_css("img.resource-image--main[alt]:not([alt=''])", count: 1)
    expect(page).to have_css("img.resource-image--blur[alt=''][aria-hidden='true']", visible: :all, count: 1)
    expect(page).not_to have_css("img:not([alt])", visible: :all)
  end

  context "without a credit" do
    let(:credits) { nil }

    it "renders no credit label" do
      render_tile(label_row: true)

      expect(page).to have_css(".resource-image--main")
      expect(page).not_to have_css(".image-credit-label")
      expect(page).not_to have_css(".-with-credit")
    end
  end

  context "without a photo of its own" do
    let(:proposal) { create(:proposal) }

    def render_proposal_tile
      render_inline(described_class.new(title: proposal.title, description: "", resource: proposal)) do |c|
        c.with_image(image: proposal.image, resource: proposal)
      end
    end

    it "shows the picture of the project, as decoration and with its credit" do
      image = proposal.projekt.page.build_image(user: create(:user), credits: "City archive", title: "Picture")
      image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
      image.save!(validate: false)
      proposal.reload

      render_proposal_tile

      expect(page).to have_css(".resource-image.-fallback img.resource-image--main[alt='']")
      expect(page).to have_css(".image-credit-label", count: 1, text: "City archive")
      expect(page).not_to have_css(".resource-image--missing-image-placeholder")
    end

    it "keeps the pattern of the module where the project has no picture either" do
      render_proposal_tile

      expect(page).to have_css(".resource-image--missing-image-placeholder")
      expect(page).not_to have_css(".resource-image.-fallback")
    end
  end

  describe "the status line of the row view" do
    def render_item(**options)
      render_inline(described_class.new(title: poll.title, description: "", resource: poll, **options)) do |c|
        c.with_row_status { "Still 5 days" }
        yield c if block_given?
      end
    end

    it "leads the foot, before what the foot offers" do
      render_item { |c| c.with_footer_section { "Take part" } }

      expect(page).to have_css(".resource-item--footer > .resource-item--row-status:first-child",
                               text: "Still 5 days")
      expect(page).to have_css(".resource-item--row-status + .resource-item--footer-section",
                               text: "Take part")
      expect(page).not_to have_css(".resource-item--footer.-row-only")
      expect(page).not_to have_css(".resource-item.-no-row-header")
    end

    it "marks a foot that holds nothing else, so that a tile shows none" do
      render_item

      expect(page).to have_css(".resource-item--footer.-row-only > .resource-item--row-status",
                               text: "Still 5 days")
    end

    it "marks an item whose status line says what the header of its tile says" do
      render_item(header_in_row: false)

      expect(page).to have_css("li.resource-item.-no-row-header")
    end

    it "renders no foot where there is neither a status line nor a section" do
      render_tile

      expect(page).not_to have_css(".resource-item--footer")
      expect(page).not_to have_css(".resource-item--row-status")
    end
  end
end

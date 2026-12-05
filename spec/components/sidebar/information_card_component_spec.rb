require "rails_helper"

# The card "Information" of an overview page stands only where the editors wrote a text of their
# own: the standard texts said what the introduction says (Tobias, 05.12.2026).
describe Sidebar::InformationCardComponent, type: :component do
  let(:component) { described_class.new(block: "proposals_index_sidebar") }

  it "is not rendered while the editors wrote no text of their own" do
    render_inline(component)

    expect(page).not_to have_css(".sidebar-card")
  end

  it "is not rendered for a block that holds only empty tags" do
    SiteCustomization::ContentBlock.custom_block_for("proposals_index_sidebar").update!(body: "<p><br></p>")

    render_inline(component)

    expect(page).not_to have_css(".sidebar-card")
  end

  it "shows the text the editors wrote in a card of the side column" do
    SiteCustomization::ContentBlock.custom_block_for("proposals_index_sidebar")
                                   .update!(body: "<p>Text of the city.</p>")

    render_inline(component)

    expect(page).to have_css(".sidebar-card--title-text", exact_text: I18n.t("custom.common.information"))
    expect(page).to have_css(".sidebar-card", text: "Text of the city.")
  end

  it "creates no content block while it looks for the text" do
    expect { render_inline(component) }.not_to change(SiteCustomization::ContentBlock, :count)
  end
end

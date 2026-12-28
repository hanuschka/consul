require "rails_helper"

# The head of an overview page: every overview takes its title and its introduction from here,
# so the title keeps the same room and the introduction the same width on all of them.
describe Resources::List::PageHeadComponent, type: :component do
  let(:options) do
    { title: "All proposals", intro_block: "proposals_index_welcome", intro_default: "Read what others propose." }
  end

  it "shows the title and below it the introduction in the column of the list" do
    render_inline(described_class.new(**options))

    expect(page).to have_css("h1.padding-on-mobile", exact_text: "All proposals")
    expect(page).to have_css("h1 + .flex-layout > .main-column > .resource-page--intro-text",
                             text: "Read what others propose.")
  end

  it "leaves the standard text out on a phone, where the list starts below the title" do
    render_inline(described_class.new(**options))

    expect(page).to have_css(".flex-layout.hide-on-mobile .resource-page--intro-text")
    expect(page).not_to have_css(".collapse-text-widget")
  end

  it "keeps the introduction an editable content block with the text of the editors" do
    SiteCustomization::ContentBlock.custom_block_for("proposals_index_welcome")
                                   .update!(body: "<p>Text of the city.</p>")

    render_inline(described_class.new(**options))

    expect(page).to have_css(".resource-page--intro-text", text: "Text of the city.")
    expect(page).not_to have_content("Read what others propose.")
  end

  # What the editors wrote themselves is meant to be read on a phone too (Tobias, 05.12.2026):
  # it is shown there and folds after six lines.
  it "shows a text of the editors on a phone too, in the building block that folds it there" do
    SiteCustomization::ContentBlock.custom_block_for("proposals_index_welcome")
                                   .update!(body: "<p>Text of the city.</p>")

    render_inline(described_class.new(**options))

    expect(page).to have_css(".flex-layout:not(.hide-on-mobile) .resource-page--intro-text " \
                             ".collapse-text-widget--inner-content.-phone", text: "Text of the city.")
    expect(page).to have_css(".collapse-text-widget button[aria-expanded='false']", visible: :all)
  end

  it "treats a block that holds only empty tags as no text of the editors" do
    SiteCustomization::ContentBlock.custom_block_for("proposals_index_welcome").update!(body: "<p><br></p>")

    render_inline(described_class.new(**options))

    expect(page).to have_css(".flex-layout.hide-on-mobile .resource-page--intro-text",
                             text: "Read what others propose.")
  end

  it "shows only the title where the introduction is switched off" do
    render_inline(described_class.new(**options, intro: false))

    expect(page).to have_css("h1", exact_text: "All proposals")
    expect(page).not_to have_css(".resource-page--intro-text")
    expect(page).not_to have_css(".flex-layout")
  end

  it "escapes a title that carries markup" do
    render_inline(described_class.new(**options, title: "Plans <b>2027</b>"))

    expect(page).to have_css("h1", exact_text: "Plans <b>2027</b>")
  end
end

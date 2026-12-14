require "rails_helper"

describe Resources::CategoryComponent, type: :component do
  it "links a report to the list of its category, with the symbol in the colour of the map" do
    category = create(:deficiency_report_category, name: "Roads", icon: "road", color: "#b3261e")
    report = create(:deficiency_report, category: category)

    render_inline(described_class.new(resource: report))

    expect(page).to have_link("Roads", href: "/deficiency_reports?dr_categories=#{category.id}")
    expect(page).to have_css("a i.fas.fa-road.dt-category-icon[aria-hidden='true'][style*='#b3261e']")
  end

  it "names the category of an idea" do
    idea = create(:idea)
    allow(idea).to receive(:category).and_return(double(name: "Green spaces"))

    render_inline(described_class.new(resource: idea))

    expect(page).to have_text("Green spaces")
    expect(page).not_to have_link
  end

  it "renders nothing without a category" do
    idea = create(:idea)
    allow(idea).to receive(:category).and_return(nil)

    render_inline(described_class.new(resource: idea))

    expect(page.text).to be_blank
  end
end

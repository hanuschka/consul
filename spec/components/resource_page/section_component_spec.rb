require "rails_helper"

describe ResourcePage::SectionComponent, type: :component do
  it "heads a section of the sheet and names it by that heading" do
    render_inline(described_class.new(title: "Where the plan stands", html_class: "plan-timeline",
                                      id: "timeline")) do |section|
      section.with_note { "Updated on 14.03.2026" }
      "The stations"
    end

    section = page.find("section.dt-detail-section.plan-timeline#timeline")
    heading = section.find(".dt-detail-section--head h2.dt-detail-section--title", text: "Where the plan stands")
    expect(section["aria-labelledby"]).to eq heading[:id]
    expect(section).to have_css(".dt-detail-section--head .dt-detail-section--note", text: "Updated on 14.03.2026")
    expect(section).to have_css(".dt-detail-section--body", text: "The stations")
  end

  it "takes a lower heading inside a section and leaves an empty note out" do
    render_inline(described_class.new(title: "Background", heading_level: 3)) { "Text" }

    expect(page).to have_css("h3.dt-detail-section--title", text: "Background")
    expect(page).not_to have_css(".dt-detail-section--note")
  end
end

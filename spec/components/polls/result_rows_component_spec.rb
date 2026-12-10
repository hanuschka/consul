require "rails_helper"

describe Polls::ResultRowsComponent, type: :component do
  let(:rows) do
    [{ label: "Under 30", count: 1200, share: 60, lead: true },
     { label: "30 and older", count: 800, share: 40, lead: false }]
  end

  it "draws one row per entry with name, share, count and bar, the largest marked" do
    render_inline(described_class.new(rows: rows))

    expect(page).to have_css("ul.dt-result-rows > li.dt-result-row", count: 2)
    expect(page).to have_css("li.dt-result-row.-lead", count: 1)
    expect(page).to have_css("li.dt-result-row.-lead .dt-result-row--label", text: "Under 30")
    expect(page).to have_css("li.dt-result-row.-lead .dt-result-row--figure strong", text: "60%")
    expect(page).to have_css("li.dt-result-row.-lead .dt-result-row--figure small", text: "· 1,200")
    expect(page).to have_css("li.dt-result-row.-lead .dt-result-row--track[aria-hidden='true'] i[style='width: 60%']")
    expect(page).not_to have_css(".dt-result-row--details")
  end

  it "takes a figure and an action of its own per row" do
    row = described_class::Row.new(label: "Yes", count: 3, share: 100, lead: true,
                                   figure: "3 points".html_safe,
                                   action: "<button class=\"dt-result-row--details\">Details</button>".html_safe)

    render_inline(described_class.new(rows: [row]))

    expect(page).to have_css(".dt-result-row--figure", exact_text: "3 points")
    expect(page).to have_css(".dt-result-row--top > button.dt-result-row--details", text: "Details")
  end
end

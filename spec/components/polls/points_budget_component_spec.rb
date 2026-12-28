require "rails_helper"

describe Polls::PointsBudgetComponent, type: :component do
  let(:texts) { "custom.polls.questions.points" }

  it "says how many points are free and draws one dot per point" do
    render_inline(described_class.new(max: 5, free: 2, texts: texts))

    expect(page).to have_css("p.dt-points-budget > span:first-child strong", text: "2")
    expect(page).to have_css("p.dt-points-budget > span:first-child",
                             text: strip_tags(I18n.t("#{texts}.budget_html", free: 2, max: 5)))
    expect(page).to have_css(".dt-points-budget--pips[aria-hidden='true'] i", count: 5)
    expect(page).to have_css(".dt-points-budget--pips i.-free", count: 2)
  end

  it "says when all points are given" do
    render_inline(described_class.new(max: 3, free: 0, texts: texts))

    expect(page).to have_css("p.dt-points-budget > span:first-child",
                             text: I18n.t("#{texts}.budget_full", max: 3))
    expect(page).not_to have_css(".dt-points-budget--pips i.-free")
  end

  it "leaves the dots out above ten points" do
    render_inline(described_class.new(max: 11, free: 11, texts: texts))

    expect(page).not_to have_css(".dt-points-budget--pips")
  end

  it "takes the texts and the class of the map" do
    render_inline(described_class.new(max: 3, free: 1, texts: "custom.polls.questions.map",
                                      html_class: "js-poll-map-points-counter"))

    expect(page).to have_css("p.dt-points-budget.js-poll-map-points-counter > span:first-child",
                             text: strip_tags(I18n.t("custom.polls.questions.map.budget_html", free: 1, max: 3)))
    expect(page).to have_css(".dt-points-budget--pips i.-free", count: 1)
  end

  def strip_tags(html)
    ActionController::Base.helpers.strip_tags(html)
  end
end

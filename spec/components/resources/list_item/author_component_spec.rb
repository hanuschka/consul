require "rails_helper"

describe Resources::ListItem::AuthorComponent, type: :component do
  let(:author) { create(:user, username: "Anna Beispiel") }
  let(:proposal) { create(:proposal, author: author) }
  let(:words) { I18n.t("custom.shared.author.submitted_on") }

  it "says in words when the entry came in, below the name" do
    render_inline(described_class.new(resource: proposal, date: Time.zone.local(2026, 12, 2, 10)))

    expect(page).to have_css("a.resource-item--author.-dated .resource-item--author-full-name", text: "Anna Beispiel")
    expect(page).to have_css(".resource-item--author-name .resource-item--author-date", text: words)
    expect(page).to have_css(".resource-item--author-date time[datetime='2026-12-02']",
                             text: I18n.l(Date.new(2026, 12, 2), format: :date_only))
  end

  it "keeps the office of the author beside the name, above the date" do
    author.update_columns(official_level: 1, official_position: "Parks department")

    render_inline(described_class.new(resource: proposal.reload, date: Time.zone.local(2026, 12, 2, 10)))

    expect(page).to have_css(".resource-item--author-head > .resource-item--author-full-name", text: "Anna Beispiel")
    expect(page).to have_css(".resource-item--author-head > .label", text: "Parks department")
    expect(page).to have_css(".resource-item--author-head + .resource-item--author-date")
  end

  it "stays a single line without a date" do
    render_inline(described_class.new(resource: proposal))

    expect(page).to have_css("a.resource-item--author")
    expect(page).not_to have_css(".resource-item--author.-dated")
    expect(page).not_to have_css(".resource-item--author-date")
    expect(page).not_to have_css(".resource-item--author-row")
  end

  it "carries a number at the end of the line, outside the link to the author" do
    render_inline(described_class.new(resource: proposal, count: 1234, count_label: "1234 supports"))

    expect(page).to have_css(".resource-item--author-row > a.resource-item--author")
    expect(page).to have_css(".resource-item--author-row > .dt-author-count[title='1234 supports']", text: "1,234")
    expect(page).to have_css(".dt-author-count .dt-sr", text: "1234 supports")
    expect(page).not_to have_css("a .dt-author-count")
  end

  it "shows a count of zero" do
    render_inline(described_class.new(resource: proposal, count: 0, count_label: "0 supports"))

    expect(page).to have_css(".dt-author-count", text: "0")
  end
end

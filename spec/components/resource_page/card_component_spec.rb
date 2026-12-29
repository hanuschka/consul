require "rails_helper"

describe ResourcePage::CardComponent do
  it "shows a heading, what the card says and its rows" do
    render_inline(described_class.new(title: "Contact", html_class: "contact")) do |card|
      card.with_row(url: "mailto:a@b.example", icon: "fas fa-envelope", text: "a@b.example",
                    label: "Write an e-mail", suffix: " to Maria")
      card.with_row(icon: "fas fa-phone", text: "über die Zentrale", label: "Phone")
      "Maria Muster"
    end

    card = page.find("section.dt-detail-card.contact.-rows")
    expect(card).to have_css("h2.dt-detail-card--title", text: "Contact")
    expect(card["aria-labelledby"]).to eq card.find("h2")[:id]
    expect(card).to have_css(".dt-detail-card--body", text: "Maria Muster")
    expect(card).to have_css("ul.dt-detail-rows li", count: 2)
    expect(card).to have_css("a.dt-detail-row[href='mailto:a@b.example'] i.fa-envelope[aria-hidden='true']")
    expect(card).to have_css("a.dt-detail-row .dt-detail-row--text", text: "Write an e-mail: a@b.example to Maria")
    expect(card).to have_css("a.dt-detail-row .dt-detail-row--go.fa-chevron-right")
    # A phone number that cannot be dialled only says something: no link, no arrow.
    expect(card).to have_css("div.dt-detail-row.-static", text: "über die Zentrale")
    expect(card).not_to have_css("div.dt-detail-row .dt-detail-row--go")
  end

  it "points out of the platform where a row leaves it" do
    render_inline(described_class.new(title: "Links")) do |card|
      card.with_row(url: "https://example.org", icon: "fas fa-link", text: "Plan", go: :external,
                    target: "_blank", rel: "noopener")
    end

    expect(page).to have_css("a.dt-detail-row[target='_blank'][rel='noopener'] .dt-detail-row--go.fa-external-link-alt")
  end

  it "says a sentence below the rows" do
    render_inline(described_class.new(title: "Yours")) do |card|
      card.with_row(url: "/edit", icon: "fas fa-pen", text: "Edit")
      card.with_note { "Deactivated offers are hidden." }
    end

    expect(page).to have_css("p.dt-detail-card--note", text: "Deactivated offers are hidden.")
  end

  it "shows nothing without content and rows" do
    render_inline(described_class.new(title: "Empty"))

    expect(page).not_to have_css("section")
  end
end

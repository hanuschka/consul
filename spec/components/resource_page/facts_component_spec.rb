require "rails_helper"

describe ResourcePage::FactsComponent, type: :component do
  it "lists the facts under a title that names the list" do
    render_inline(described_class.new(title: "Auf einen Blick",
                                      items: [{ icon: "fas fa-map-marker-alt", label: "Gebiet", text: "Altstadt" }]))

    title = page.find("section.dt-detail-facts h2.dt-detail-facts--title", text: "Auf einen Blick")

    expect(page).to have_css("section.dt-detail-facts[aria-labelledby='#{title[:id]}']")
    expect(page).to have_css("ul.dt-detail-facts--list li", count: 1)
    expect(page).to have_css("li i.fas.fa-map-marker-alt[aria-hidden='true']")
    expect(page).to have_css("li b", text: "Gebiet")
    expect(page).to have_css("li", text: "Gebiet: Altstadt")
  end

  it "takes a value with more than text from a block" do
    render_inline(described_class.new(title: "Auf einen Blick")) do |facts|
      facts.with_fact(icon: "fas fa-users", label: "Beteiligung") do
        "Formell <button type=\"button\">Was heißt das?</button>".html_safe
      end
    end

    expect(page).to have_css("li", text: "Beteiligung: Formell")
    expect(page).to have_css("li span button", text: "Was heißt das?")
  end

  it "leaves out a fact without a value and the whole list without a fact" do
    render_inline(described_class.new(title: "Auf einen Blick",
                                      items: [{ icon: "fas fa-coins", label: "Kosten", text: "" },
                                              { icon: "fas fa-code-branch", label: "Version", text: "2" }]))

    expect(page).to have_css("li", count: 1)
    expect(page).not_to have_css("li", text: "Kosten")

    render_inline(described_class.new(title: "Auf einen Blick"))

    expect(page).not_to have_css(".dt-detail-facts")
  end

  it "has a slim form, a heading level, an id and a class of its place to choose" do
    render_inline(described_class.new(title: "Auf einen Blick", side: true, heading_level: 3,
                                      title_id: "plan-facts", html_class: "plan-glance",
                                      items: [{ icon: "fas fa-code-branch", label: "Version", text: "2" }]))

    expect(page).to have_css("section.dt-detail-facts.-side.plan-glance[aria-labelledby='plan-facts']")
    expect(page).to have_css("h3#plan-facts")
  end
end

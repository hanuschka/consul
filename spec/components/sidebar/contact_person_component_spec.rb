require "rails_helper"

describe Sidebar::ContactPersonComponent, type: :component do
  def key(name, **options)
    I18n.t("components.sidebar.contact_person_component.#{name}", **options)
  end

  def target_blank
    I18n.t("shared.target_blank").strip
  end

  it "is not rendered when every value is blank" do
    render_inline(Sidebar::ContactPersonComponent.new(name: "", role: nil, phone: " ", email: nil))

    expect(page).not_to have_css(".sidebar-contact-person")
  end

  it "heads the card like every card of the side column" do
    render_inline(Sidebar::ContactPersonComponent.new(role: "Team Stadtplanung"))

    card = page.find("section.dt-detail-card.sidebar-contact-person")
    expect(card).to have_css("h2.dt-detail-card--title", text: key("title"))
    expect(card["aria-labelledby"]).to eq card.find("h2")[:id]
    expect(card).to have_css(".sidebar-contact-person--role", text: "Team Stadtplanung")
  end

  it "builds the initials from the first and last name, skipping titles" do
    render_inline(Sidebar::ContactPersonComponent.new(name: "Dr. Maria von Muster"))

    expect(page.find(".sidebar-contact-person--initials").text.strip).to eq "MM"
    expect(page).to have_css(".sidebar-contact-person--initials[aria-hidden='true']")
  end

  it "uses a single initial for a single name" do
    render_inline(Sidebar::ContactPersonComponent.new(name: "maria"))

    expect(page.find(".sidebar-contact-person--initials").text.strip).to eq "M"
  end

  it "names nobody without a name or a role, but keeps the ways to get in touch" do
    render_inline(Sidebar::ContactPersonComponent.new(email: "stadtplanung@jena.example"))

    expect(page).not_to have_css(".sidebar-contact-person--who")
    expect(page).to have_css("a.dt-detail-row[href='mailto:stadtplanung@jena.example']")
  end

  it "shows a symbol instead of the initials when one is given" do
    render_inline(Sidebar::ContactPersonComponent.new(name: "Volkshochschule Jena", icon: "building"))

    expect(page).to have_css(".sidebar-contact-person--initials i.fa-building")
    expect(page.find(".sidebar-contact-person--initials").text.strip).to eq ""
  end

  it "offers each way to get in touch as a row of the card, mail first" do
    render_inline(Sidebar::ContactPersonComponent.new(
      name: "Maria Muster", email: "maria@jena.example", phone: "+49 3641 49-0",
      website: "https://www.vhs.jena.example/kurse"
    ))

    rows = page.all(".dt-detail-rows li .dt-detail-row")
    expect(rows.map { |row| row[:href] }).to eq [
      "mailto:maria@jena.example", "tel:+493641490", "https://www.vhs.jena.example/kurse"
    ]
    expect(rows.map { |row| row.find(".dt-detail-row--text").text.squish }).to eq [
      "#{key("write_email")}: maria@jena.example #{key("to_name", name: "Maria Muster")}",
      "#{key("phone")}: +49 3641 49-0",
      "#{key("website")}: vhs.jena.example #{target_blank}"
    ]
    expect(rows.last[:target]).to eq "_blank"
    expect(rows.last[:rel]).to eq "noopener"
    expect(rows.last).to have_css(".dt-detail-row--go.fa-external-link-alt[aria-hidden='true']")
    expect(rows.first).to have_css(".dt-detail-row--go.fa-chevron-right[aria-hidden='true']")
  end

  it "shows a phone note without digits as a row that leads nowhere" do
    render_inline(Sidebar::ContactPersonComponent.new(phone: "über die Zentrale"))

    expect(page).not_to have_css("a[href^='tel:']")
    row = page.find("div.dt-detail-row.-static")
    expect(row.text.squish).to eq "#{key("phone")}: über die Zentrale"
    expect(row).not_to have_css(".dt-detail-row--go")
  end

  it "gives the e-mail link a name that stands on its own" do
    render_inline(Sidebar::ContactPersonComponent.new(name: "Maria Muster", email: "maria@jena.example"))

    expect(page).to have_link "#{key("write_email")}: maria@jena.example #{key("to_name", name: "Maria Muster")}",
                              href: "mailto:maria@jena.example", exact: true

    render_inline(Sidebar::ContactPersonComponent.new(email: "stadtplanung@jena.example"))

    expect(page).to have_link "#{key("write_email")}: stadtplanung@jena.example",
                              href: "mailto:stadtplanung@jena.example", exact: true
  end
end

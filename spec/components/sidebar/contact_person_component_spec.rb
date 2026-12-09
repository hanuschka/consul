require "rails_helper"

describe Sidebar::ContactPersonComponent, type: :component do
  def sign_in(user)
    allow(vc_test_controller).to receive(:current_user).and_return(user)
  end

  def key(name, **options)
    I18n.t("components.sidebar.contact_person_component.#{name}", **options)
  end

  it "is not rendered when every value is blank" do
    render_inline(Sidebar::ContactPersonComponent.new(name: "", role: nil, phone: " ", email: nil))

    expect(page).not_to have_css(".sidebar-contact-person")
  end

  it "labels the card with a heading for screen readers" do
    render_inline(Sidebar::ContactPersonComponent.new(role: "Team Stadtplanung"))

    expect(page).to have_css("section.sidebar-contact-person h2.show-for-sr", text: key("title"))
  end

  it "builds the initials from the first and last name, skipping titles" do
    render_inline(Sidebar::ContactPersonComponent.new(name: "Dr. Maria von Muster"))

    expect(page.find(".sidebar-contact-person--initials").text.strip).to eq "MM"
  end

  it "uses a single initial for a single name" do
    render_inline(Sidebar::ContactPersonComponent.new(name: "maria"))

    expect(page.find(".sidebar-contact-person--initials").text.strip).to eq "M"
  end

  it "shows a user icon without a name" do
    render_inline(Sidebar::ContactPersonComponent.new(email: "stadtplanung@jena.example"))

    expect(page).to have_css(".sidebar-contact-person--initials i.fa-user")
    expect(page).not_to have_css(".sidebar-contact-person--name")
  end

  it "links a phone number with digits only" do
    render_inline(Sidebar::ContactPersonComponent.new(phone: "+49 3641 49-0"))

    expect(page.find("a[href='tel:+493641490']").text.squish).to eq "#{key("phone")}: +49 3641 49-0"

    render_inline(Sidebar::ContactPersonComponent.new(phone: "über die Zentrale"))

    expect(page).not_to have_css("a[href^='tel:']")
    expect(page).to have_text "über die Zentrale"
  end

  it "links the website by its host and opens it in a new tab" do
    render_inline(Sidebar::ContactPersonComponent.new(website: "https://www.vhs.jena.example/kurse?id=7"))

    link = page.find("a[href='https://www.vhs.jena.example/kurse?id=7']")
    expect(link.text.squish).to eq "#{key("website")}: vhs.jena.example #{I18n.t("shared.target_blank").strip}"
    expect(link[:target]).to eq "_blank"
  end

  it "shows a symbol instead of the initials when one is given" do
    render_inline(Sidebar::ContactPersonComponent.new(name: "Volkshochschule Jena", icon: "building"))

    expect(page).to have_css(".sidebar-contact-person--initials i.fa-building")
    expect(page.find(".sidebar-contact-person--initials").text.strip).to eq ""
  end

  it "offers the contact ways as buttons, the first one as the main action" do
    render_inline(Sidebar::ContactPersonComponent.new(
      name: "Maria Muster", email: "maria@jena.example", phone: "+49 3641 49-0",
      website: "https://www.vhs.jena.example/kurse"
    ))

    mail = page.find("a.button[href='mailto:maria@jena.example']")
    expect(mail.text.squish).to eq "#{key("write_email")} #{key("to_name", name: "Maria Muster")}"
    expect(mail[:class]).not_to include "hollow"

    phone = page.find("a.button[href='tel:+493641490']")
    expect(phone.text.squish).to eq "#{key("phone")}: +49 3641 49-0"
    expect(phone[:class]).to include "hollow"

    website = page.find("a.button[href='https://www.vhs.jena.example/kurse']")
    expect(website.text.squish).to eq "#{key("website")}: vhs.jena.example #{I18n.t("shared.target_blank").strip}"
    expect(website[:class]).to include "hollow"
    expect(website[:target]).to eq "_blank"
  end

  it "makes the phone number the main action without an e-mail address" do
    render_inline(Sidebar::ContactPersonComponent.new(
      phone: "+49 3641 49-0", website: "https://www.vhs.jena.example"
    ))

    expect(page.find("a[href='tel:+493641490']")[:class]).not_to include "hollow"
    expect(page.find("a[href='https://www.vhs.jena.example']")[:class]).to include "hollow"
  end

  it "shows a phone note without digits as text between the buttons" do
    render_inline(Sidebar::ContactPersonComponent.new(phone: "über die Zentrale"))

    expect(page).not_to have_css("a[href^='tel:']")
    expect(page.find(".sidebar-contact-person--note").text.squish).to eq "#{key("phone")}: über die Zentrale"
  end

  it "gives the e-mail link a name that stands on its own" do
    render_inline(Sidebar::ContactPersonComponent.new(name: "Maria Muster", email: "maria@jena.example"))

    expect(page).to have_link "#{key("write_email")} #{key("to_name", name: "Maria Muster")}",
                              href: "mailto:maria@jena.example", exact: true

    render_inline(Sidebar::ContactPersonComponent.new(email: "stadtplanung@jena.example"))

    expect(page).to have_link key("write_email"), href: "mailto:stadtplanung@jena.example", exact: true
  end
end

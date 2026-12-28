require "rails_helper"

describe Kern::FlashComponent do
  it "shows a single message as one line" do
    render_inline(described_class.new(flash: { notice: "Gespeichert." }))

    expect(page).to have_css(".kern-flash--success span", text: "Gespeichert.")
    expect(page).not_to have_css(".kern-flash ul")
  end

  it "shows a list with one entry as one line" do
    render_inline(described_class.new(flash: { alert: ["Nur eins."] }))

    expect(page).to have_css(".kern-flash--danger > span", exact_text: "Nur eins.")
    expect(page).not_to have_css(".kern-flash ul")
  end

  it "shows a list as a heading line and one item per entry" do
    render_inline(described_class.new(flash: { alert: ["Es fehlen Übersetzungen:", "Englisch: Ja", "Türkisch: Nein"] }))

    expect(page).to have_css(".kern-flash--danger .kern-flash__heading", text: "Es fehlen Übersetzungen:")
    expect(page.all(".kern-flash--danger li").map(&:text)).to eq ["Englisch: Ja", "Türkisch: Nein"]
  end

  it "escapes the entries" do
    render_inline(described_class.new(flash: { alert: ["Kopf", "<b>fett</b>"] }))

    expect(page).not_to have_css(".kern-flash b")
    expect(page).to have_css(".kern-flash li", text: "<b>fett</b>")
  end
end

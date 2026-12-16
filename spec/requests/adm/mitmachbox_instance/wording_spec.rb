require "rails_helper"

# The wording of the instance page texts that came up beyond the Etappe 8 text
# table, and of the Mitmachbox phase messages, as agreed in the parity
# acceptance (CON-3434, Teil 3).
describe "Adm Mitmachbox instance wording" do
  let(:scope) { "adm.mitmachbox_instance" }

  it "says plainly that no order was shipped or cancelled" do
    key = "#{scope}.print_orders.none_filtered"

    expect(I18n.t("#{key}.versendet", locale: :de)).to eq "Noch kein Auftrag versendet."
    expect(I18n.t("#{key}.storniert", locale: :de)).to eq "Kein Auftrag storniert."
    expect(I18n.t("#{key}.versendet", locale: :en)).to eq "No order shipped yet."
    expect(I18n.t("#{key}.storniert", locale: :en)).to eq "No order cancelled."
  end

  it "explains that unused pictures take up the platform's six slots of a Dauertafel" do
    expect(I18n.t("#{scope}.dauertafel.assets.unused_hint", locale: :de)).to eq(
      "Gespeicherte Bilder ohne Verwendung. Sie belegen Plätze: " \
      "Je Dauertafel nimmt die Plattform höchstens sechs Dateien an."
    )
    expect(I18n.t("#{scope}.dauertafel.assets.unused_hint", locale: :en)).to eq(
      "Stored pictures without a use. They take up slots: " \
      "the platform accepts at most six files per Dauertafel."
    )
  end

  it "says that downloading the print file marks the plate as printed" do
    expect(I18n.t("#{scope}.dauertafel.plate_pdf_text", locale: :de)).to eq(
      "Für die Druckerei. Mit dem Herunterladen gilt die Platte als gedruckt."
    )
    expect(I18n.t("#{scope}.dauertafel.plate_pdf_text", locale: :en)).to eq(
      "For the print shop. Downloading marks the plate as printed."
    )
  end

  it "says that a survey moved to another platform project can no longer be managed from Consul" do
    key = "adm.projekts.mitmachbox.errors.deployment_foreign_project"

    expect(I18n.t(key, locale: :de)).to eq(
      "Die Umfrage dieser Phase liegt auf der Mitmachbox-Plattform inzwischen in einem anderen Projekt. " \
      "Boxen, Ergebnisse und Freitexte lassen sich deshalb hier in Consul nicht mehr bearbeiten."
    )
    expect(I18n.t(key, locale: :en)).to eq(
      "On the Mitmachbox platform, this phase's survey is now in another project. " \
      "Boxes, results and free texts can therefore no longer be managed here in Consul."
    )
  end

  it "offers the evaluation's newer thank-you line as a suggestion" do
    key = "adm.projekts.projekts.press.content.dank_update"

    expect(I18n.t(key, locale: :de, dank: "Danke für 2 Teilnahmen!"))
      .to eq "Die Auswertung zählt inzwischen anders. Vorschlag: „Danke für 2 Teilnahmen!“"
    expect(I18n.t(key, locale: :en, dank: "Thanks for 2 participations!"))
      .to eq "The evaluation counts differently by now. Suggestion: “Thanks for 2 participations!”"
  end
end

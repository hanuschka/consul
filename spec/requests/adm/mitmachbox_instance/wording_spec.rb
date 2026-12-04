require "rails_helper"

# The wording of the instance page texts that came up beyond the Etappe 8 text
# table, as agreed in the parity acceptance (CON-3434, Teil 3).
describe "Adm Mitmachbox instance wording" do
  let(:scope) { "adm.mitmachbox_instance" }

  it "says plainly that no order was shipped or cancelled" do
    expect(I18n.t("#{scope}.print_orders.none_filtered.versendet", locale: :de)).to eq "Noch kein Auftrag versendet."
    expect(I18n.t("#{scope}.print_orders.none_filtered.storniert", locale: :de)).to eq "Kein Auftrag storniert."
    expect(I18n.t("#{scope}.print_orders.none_filtered.versendet", locale: :en)).to eq "No order shipped yet."
    expect(I18n.t("#{scope}.print_orders.none_filtered.storniert", locale: :en)).to eq "No order cancelled."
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
end

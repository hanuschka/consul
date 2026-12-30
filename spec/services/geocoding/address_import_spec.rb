require "rails_helper"

describe Geocoding::AddressImport do
  let(:header) do
    "oid,qualitaet,gemeinde,ortsteil,strasse,hausnummer,zusatz,hausnummer_voll,plz,ort,adresse," \
      "utm32_ost,utm32_nord,lat,lng"
  end

  def csv_file(*lines)
    file = Tempfile.new(["addresses", ".csv"])
    file.write([header, *lines].join("\n"))
    file.close
    file.path
  end

  def line(oid, street, number, lat, lng, postcode: "12345")
    "#{oid},A,Musterstadt,Mitte,#{street},#{number},,#{number},#{postcode},Musterstadt," \
      "\"#{street} #{number}, #{postcode} Musterstadt\",0,0,#{lat},#{lng}"
  end

  let(:first_delivery) do
    csv_file(
      line("ADDR1", "Rathausplatz", "1", "51.5000001", "10.2500001"),
      line("ADDR2", "Marktstraße", "4a", "51.5010000", "10.2510000"),
      line("ADDR3", "Hafenweg", "7", "51.5020000", "10.2520000")
    )
  end

  it "imports every address of a delivery" do
    result = described_class.call(first_delivery)

    expect(result).to have_attributes(added: 3, changed: 0, removed: 0, skipped_lines: [])
    address = Geocoding::Address.find_by!(oid: "ADDR2")
    expect(address).to have_attributes(street: "Marktstraße", house_number: "4a", postcode: "12345",
                                       place: "Musterstadt",
                                       search_text: "marktstraße 4a 12345 musterstadt")
    expect(address.latitude).to eq BigDecimal("51.501")
  end

  it "adds, changes and removes by the official id when a new delivery comes" do
    described_class.call(first_delivery)
    kept_id = Geocoding::Address.find_by!(oid: "ADDR1").id

    second_delivery = csv_file(
      line("ADDR1", "Rathausplatz", "1", "51.5000001", "10.2500001"),
      line("ADDR2", "Marktstraße", "4b", "51.5010000", "10.2510000"),
      line("ADDR4", "Bahnhofstraße", "2", "51.5030000", "10.2530000")
    )
    result = described_class.call(second_delivery)

    expect(result).to have_attributes(added: 1, changed: 1, removed: 1)
    expect(Geocoding::Address.pluck(:oid)).to match_array %w[ADDR1 ADDR2 ADDR4]
    expect(Geocoding::Address.find_by!(oid: "ADDR2").house_number).to eq "4b"
    expect(Geocoding::Address.find_by!(oid: "ADDR1").id).to eq kept_id
  end

  it "skips broken lines and names them" do
    file = csv_file(
      line("ADDR1", "Rathausplatz", "1", "51.5", "10.25"),
      line("", "Ohne Kennung", "1", "51.5", "10.25"),
      line("ADDR3", "Hafenweg", "7", "keine Zahl", "10.25"),
      line("ADDR4", "Hafenweg", "9", "95", "10.25")
    )

    result = described_class.call(file)

    expect(result.skipped_lines).to eq [3, 4, 5]
    expect(Geocoding::Address.pluck(:oid)).to eq ["ADDR1"]
    expect(result.to_s).to eq "1 added, 0 changed, 0 removed, 3 skipped (lines 3, 4, 5)"
  end
end

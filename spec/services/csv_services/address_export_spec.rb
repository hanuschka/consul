require "rails_helper"

describe "Addresses in contribution exports" do
  def parse(csv)
    CSV.parse(csv, col_sep: ";", headers: true)
  end

  def locate(mappable, address)
    (mappable.map_location || create(:map_location, mappable: mappable)).update_columns(approximated_address: address)
  end

  describe "deficiency reports" do
    let(:report) { create(:deficiency_report) }

    def address_in_export
      parse(CsvServices::DeficiencyReportsExporter.call(DeficiencyReport.where(id: report.id))).first["Standort"]
    end

    it "guards an address that starts like a spreadsheet formula" do
      locate(report, "=SUM(A1:A9)")

      expect(address_in_export).to eq "^SUM(A1:A9)"
    end

    it "exports any other address unchanged" do
      locate(report, "Hauptstraße 5")

      expect(address_in_export).to eq "Hauptstraße 5"
    end
  end

  describe "ideas" do
    let(:idea) { create(:idea) }

    def address_in_export
      parse(CsvServices::IdeasExporter.call(Idea.where(id: idea.id))).first["Standort"]
    end

    it "guards an address that starts like a spreadsheet formula" do
      locate(idea, "=SUM(A1:A9)")

      expect(address_in_export).to eq "^SUM(A1:A9)"
    end

    it "exports any other address unchanged" do
      locate(idea, "Hauptstraße 5")

      expect(address_in_export).to eq "Hauptstraße 5"
    end
  end

  describe "proposals" do
    let(:proposal) { create(:proposal) }

    def export
      parse(CsvServices::ProposalsExporter.call(Proposal.where(id: proposal.id)))
    end

    def address_in_export
      export.first["address"]
    end

    it "exports the address of the location next to its geometry" do
      locate(proposal, "Hauptstraße 5")

      expect(address_in_export).to eq "Hauptstraße 5"
      expect(export.headers.index("address")).to eq export.headers.index("geometry") + 1
    end

    it "guards an address that starts like a spreadsheet formula" do
      locate(proposal, "=SUM(A1:A9)")

      expect(address_in_export).to eq "^SUM(A1:A9)"
    end

    it "leaves the address empty for a proposal without a location" do
      expect(proposal.map_location).to be_nil
      expect(address_in_export).to be_blank
    end
  end
end

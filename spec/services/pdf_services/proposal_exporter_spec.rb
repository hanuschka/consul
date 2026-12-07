require "rails_helper"

describe PdfServices::ProposalExporter do
  let(:host) { "example.org" }
  let(:projekt) { create(:projekt, name: "Playground") }
  let(:phase) { create(:proposal_phase, projekt: projekt, phase_tab_name: "Collecting ideas") }
  let(:proposal_url) { Rails.application.routes.url_helpers.proposal_url(proposal, host: host) }

  def pdf_text(pdf)
    PDF::Reader.new(StringIO.new(pdf.render)).pages.map(&:text).join("\n").gsub(/\s+/, " ")
  end

  def row_pattern(label, value)
    /#{Regexp.escape(label)}:\s*#{Regexp.escape(value.to_s)}/
  end

  describe "#call" do
    context "with a plain proposal" do
      let(:proposal) do
        create(:proposal, projekt_phase: phase, title: "Swings for everyone", description: "Add two swings to the square",
                          admin_accepted: false)
      end

      it "returns a Prawn document that renders as a PDF" do
        pdf = described_class.new(proposal, host).call

        expect(pdf).to be_a(Prawn::Document)
        expect(pdf.render).to start_with("%PDF")
      end

      it "writes the banner title, the description and the meta rows" do
        text = pdf_text(described_class.new(proposal, host).call)

        expect(text).to include("Swings for everyone (#{proposal.id})")
        expect(text).to include("Add two swings to the square")
        expect(text).to match(row_pattern(Proposal.human_attribute_name(:projekt_phase, default: "Projekt"),
                                          "Playground — Collecting ideas"))
        expect(text).to match(row_pattern(Proposal.human_attribute_name(:author, default: "Autor"),
                                          proposal.author.username))
        expect(text).to match(row_pattern(Proposal.human_attribute_name(:created_at, default: "Erstellt am"),
                                          I18n.l(proposal.created_at, format: :long)))
        expect(text).to match(row_pattern(Proposal.human_attribute_name(:cached_votes_up, default: "Unterstützung"),
                                          proposal.total_votes))
        expect(text).to match(row_pattern("Link", proposal_url))
      end

      it "leaves out the summary, the acceptance row and the geozone row" do
        text = pdf_text(described_class.new(proposal, host).call)

        expect(text).not_to include(Proposal.human_attribute_name(:summary, default: "Zusammenfassung"))
        expect(text).not_to include("#{I18n.t("custom.admin.proposals.show.admin_accepted", default: "Akzeptiert")}:")
        expect(text).not_to include("#{Proposal.human_attribute_name(:geozone, default: "Bezirk")}:")
      end
    end

    context "with a summary, an admin acceptance and a geozone" do
      let(:geozone) { create(:geozone, name: "Northtown") }
      let(:proposal) do
        create(:proposal, projekt_phase: phase, summary: "Short summary of the swing idea",
                          admin_accepted: true, geozone: geozone)
      end

      it "adds the summary section and the extra meta rows" do
        text = pdf_text(described_class.new(proposal, host).call)

        expect(text).to include(Proposal.human_attribute_name(:summary, default: "Zusammenfassung"))
        expect(text).to include("Short summary of the swing idea")
        expect(text).to match(row_pattern(I18n.t("custom.admin.proposals.show.admin_accepted", default: "Akzeptiert"),
                                          "Ja"))
        expect(text).to match(row_pattern(Proposal.human_attribute_name(:geozone, default: "Bezirk"), "Northtown"))
      end
    end
  end
end

require "rails_helper"

describe PdfServices::IdeaExporter do
  let(:host) { "example.org" }
  let(:idea_url) { Rails.application.routes.url_helpers.idea_url(idea, host: host) }

  def pdf_text(pdf)
    PDF::Reader.new(StringIO.new(pdf.render)).pages.map(&:text).join("\n").gsub(/\s+/, " ")
  end

  def row_pattern(label, value)
    /#{Regexp.escape(label)}:\s*#{Regexp.escape(value.to_s)}/
  end

  describe "#call" do
    context "with a pending idea" do
      let(:idea) { create(:idea, title: "Bench by the river", description: "More seating along the riverside") }

      it "returns a Prawn document that renders as a PDF" do
        pdf = described_class.new(idea, host).call

        expect(pdf).to be_a(Prawn::Document)
        expect(pdf.render).to start_with("%PDF")
      end

      it "writes the banner title, the description and the meta rows" do
        text = pdf_text(described_class.new(idea, host).call)

        expect(text).to include("Bench by the river (#{idea.id})")
        expect(text).to include("More seating along the riverside")
        expect(text).to match(row_pattern(I18n.t("custom.admin.ideas.show.created_at"),
                                          I18n.l(idea.created_at, format: :long)))
        expect(text).to match(row_pattern(I18n.t("custom.admin.ideas.show.updated_at"),
                                          I18n.l(idea.updated_at, format: :long)))
        expect(text).to match(row_pattern(I18n.t("custom.admin.ideas.show.status"), I18n.t("ideas.status.pending")))
        expect(text).to match(row_pattern("Link", idea_url))
      end

      it "leaves out the optional rows" do
        text = pdf_text(described_class.new(idea, host).call)

        expect(text).not_to include("#{I18n.t("custom.admin.ideas.show.admin_accepted_at")}:")
        expect(text).not_to include("#{I18n.t("custom.admin.ideas.show.category")}:")
        expect(text).not_to include("#{Idea.human_attribute_name(:approximated_address)}:")
      end
    end

    context "with an accepted idea that has a category and an address" do
      let(:category) { Idea::Category.create!(name: "Mobility") }
      let(:idea) { create(:idea, :accepted, category: category) }

      before do
        create(:map_location, mappable: idea, approximated_address: "Teststrasse 5")
        idea.reload
      end

      it "adds the acceptance date, the category and the address to the meta card" do
        text = pdf_text(described_class.new(idea, host).call)

        expect(text).to match(row_pattern(I18n.t("custom.admin.ideas.show.status"), I18n.t("ideas.status.active")))
        expect(text).to match(row_pattern(I18n.t("custom.admin.ideas.show.admin_accepted_at"),
                                          I18n.l(idea.admin_accepted_at, format: :long)))
        expect(text).to match(row_pattern(I18n.t("custom.admin.ideas.show.category"), "Mobility"))
        expect(text).to match(row_pattern(Idea.human_attribute_name(:approximated_address), "Teststrasse 5"))
      end
    end
  end
end

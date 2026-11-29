require "rails_helper"

describe Adm::Projekts::EvaluationHelper do
  let(:type) { "ProjektPhase::MitmachboxPhase" }

  it "gives the Mitmachbox phase its own cyan palette" do
    palette = helper.evaluation_phase_palette[type]

    expect(palette).to eq(
      accent: "#0E7490",
      accent_light: "#CFFAFE",
      shades: ["#0E7490", "#0891B2", "#06B6D4", "#22D3EE", "#67E8F9", "#CFFAFE"]
    )
  end

  it "uses a palette that differs from the four other phase types" do
    palettes = helper.evaluation_phase_palette
    others = (helper.evaluation_phase_kpi_config.keys - [type]).map { |key| palettes[key][:accent] }

    expect(others).not_to include(palettes[type][:accent])
  end

  it "counts responses on the phase card" do
    expect(helper.evaluation_phase_kpi_config[type]).to eq(
      kpi_key: "responses_total",
      kpi_label_key: "adm.projekts.projekts.evaluation.mitmachbox_responses",
      subtitle_key: "adm.projekts.projekts.evaluation.mitmachbox_phase"
    )
  end

  it "renders the section with the mitmachbox_phase_section partial" do
    expect(helper.evaluation_phase_section_partial[type]).to eq("mitmachbox_phase_section")
  end

  it "has German and English copy for the card keys and the new switches" do
    I18n.available_locales.select { |locale| %i[de en].include?(locale) }.each do |locale|
      I18n.with_locale(locale) do
        config = helper.evaluation_phase_kpi_config[type]

        expect(I18n.exists?(config[:kpi_label_key])).to be(true)
        expect(I18n.exists?(config[:subtitle_key])).to be(true)

        %w[channels hours languages crosstabs rounds].each do |key|
          expect(I18n.exists?("adm.projekts.projekts.evaluation.pdf_options.sections.#{key}")).to be(true)
          expect(I18n.exists?("adm.projekts.projekts.evaluation.pdf_options.section_descriptions.#{key}")).to be(true)
        end
      end
    end
  end

  it "lists all Mitmachbox sections as stats and none as AI" do
    sections = PdfServices::EvaluationPdfSelection.available_sections(type)
    allow(Ai::Settings).to receive(:ai_available?).and_return(true)

    groups = helper.evaluation_visibility_subgroups(sections)

    expect(groups.find { |group| group[:key] == "stats" }[:sections]).to eq(sections)
    expect(groups.find { |group| group[:key] == "ai" }[:sections]).to be_empty
  end
end

describe PdfServices::EvaluationPdfSelection do
  it "offers the Mitmachbox sections in display order" do
    expect(described_class.available_sections("ProjektPhase::MitmachboxPhase")).to eq(
      %w[kpis timeline channels hours languages questions rounds crosstabs open_responses]
    )
  end

  it "offers the round comparison for Mitmachbox phases only" do
    others = described_class::PHASE_SECTIONS.except("ProjektPhase::MitmachboxPhase").values.flatten

    expect(others).not_to include("rounds")
  end

  it "accepts the new section keys from the PDF options form" do
    expect(described_class::ALL_SECTIONS).to include("channels", "hours", "languages", "crosstabs", "rounds")
  end
end

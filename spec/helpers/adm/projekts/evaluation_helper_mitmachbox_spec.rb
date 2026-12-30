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

  describe "#evaluation_report_header_metrics" do
    let(:totals) { { "total_participants" => 40, "total_contributions" => 0, "total_supports" => 0 } }

    around { |example| I18n.with_locale(:de, &example) }

    def labels(totals, types)
      helper.evaluation_report_header_metrics(totals, types).map { |metric| metric[:label] }
    end

    it "counts the answers alone for a project of Mitmachbox phases only" do
      expect(helper.evaluation_report_header_metrics(totals, [type, type]))
        .to eq [{ value: 40, label: "Antworten" }]
    end

    it "keeps participants, contributions and supports next to a proposal phase" do
      expect(labels(totals, [type, "ProjektPhase::ProposalPhase"]))
        .to eq %w[Teilnehmende Beiträge Unterstützungen]
    end

    it "keeps contributions without supports next to a comment phase" do
      expect(labels(totals, [type, "ProjektPhase::CommentPhase"])).to eq %w[Teilnehmende Beiträge]
    end

    it "keeps a figure that is not zero" do
      expect(labels(totals.merge("total_supports" => 3), [type])).to eq %w[Antworten Unterstützungen]
    end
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

  it "keeps the switch of the themes without AI, or saving the page would turn them off" do
    allow(Ai::Settings).to receive(:ai_available?).and_return(false)

    groups = helper.evaluation_visibility_subgroups(%w[kpis key_findings themes ai_questions])

    expect(groups.to_h { [it[:key], it[:sections]] }).to eq("stats" => ["kpis"], "ai" => ["themes"])
  end

  describe "the visibility groups" do
    let(:stats_sections) { %w[kpis timeline channels hours languages questions rounds crosstabs open_responses] }

    def groups
      sections = PdfServices::EvaluationPdfSelection.available_sections(type)

      helper.evaluation_visibility_subgroups(sections).to_h { |group| [group[:key], group[:sections]] }
    end

    it "lists all Mitmachbox sections as stats and none as AI without AI" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(false)

      expect(groups["stats"]).to eq(stats_sections)
      expect(groups["ai"]).to be_empty
    end

    it "appends key_findings and ai_questions as AI sections when AI is available" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)

      expect(PdfServices::EvaluationPdfSelection.available_sections(type)).to eq(stats_sections + %w[key_findings ai_questions])
      expect(groups["stats"]).to eq(stats_sections)
      expect(groups["ai"]).to eq(%w[key_findings ai_questions])
    end
  end

  describe "#phase_summary_sections" do
    it "keeps the unverified flag of a section and adds none to an unflagged one" do
      sections = helper.phase_summary_sections(
        [{ "heading" => "Beteiligung", "body" => "40 Antworten.", "unverified" => true },
         { heading: "Orte", body: "30 am Rathaus.", unverified: true },
         { "heading" => "Sprachen", "body" => "Alle auf Deutsch.", "unverified" => false },
         { "heading" => "Zeit", "body" => "Vormittags." }]
      )

      expect(sections).to eq [
        { "heading" => "Beteiligung", "body" => "40 Antworten.", "unverified" => true },
        { "heading" => "Orte", "body" => "30 am Rathaus.", "unverified" => true },
        { "heading" => "Sprachen", "body" => "Alle auf Deutsch." },
        { "heading" => "Zeit", "body" => "Vormittags." }
      ]
    end
  end
end

describe PdfServices::EvaluationPdfSelection do
  it "offers the Mitmachbox sections in display order" do
    allow(Ai::Settings).to receive(:ai_available?).and_return(false)

    expect(described_class.available_sections("ProjektPhase::MitmachboxPhase")).to eq(
      %w[kpis timeline channels hours languages questions rounds crosstabs open_responses]
    )
  end

  it "offers the round comparison for Mitmachbox phases only" do
    others = described_class::PHASE_SECTIONS.except("ProjektPhase::MitmachboxPhase").values.flatten

    expect(others).not_to include("rounds")
  end

  it "accepts the new section keys from the PDF options form" do
    expect(described_class::ALL_SECTIONS).to include("channels", "hours", "languages", "crosstabs", "rounds",
                                                     "open_answer_themes")
  end

  describe "the themes of the free texts" do
    let(:type) { "ProjektPhase::MitmachboxPhase" }
    let(:phase) { create(:mitmachbox_phase) }
    let(:switch_key) { "feature.mitmachbox.ai_open_answers" }

    before { allow(Ai::Settings).to receive(:ai_available?).and_return(true) }

    it "offers them only for a phase with AI and the switch on" do
      expect(described_class.available_sections(type, phase: phase)).not_to include("open_answer_themes")

      phase.settings.find_by(key: switch_key).update!(value: "active")

      expect(described_class.available_sections(type, phase: ProjektPhase.find(phase.id))).to eq(
        %w[kpis timeline channels hours languages questions rounds crosstabs open_responses
           key_findings ai_questions open_answer_themes]
      )
      expect(described_class.pdf_available_sections(type, phase: ProjektPhase.find(phase.id))).to include("open_answer_themes")
    end

    it "does not offer them without a phase to ask" do
      expect(described_class.available_sections(type)).not_to include("open_answer_themes")
    end

    it "does not offer them without AI, with the switch stored on" do
      phase.settings.find_by(key: switch_key).update!(value: "active")
      allow(Ai::Settings).to receive(:ai_available?).and_return(false)

      expect(described_class.available_sections(type, phase: phase.reload)).not_to include("open_answer_themes")
    end

    it "does not offer them for other phase types" do
      expect(described_class.available_sections("ProjektPhase::CommentPhase", phase: phase)).not_to include("open_answer_themes")
    end

    it "counts as an AI section and lands in the AI group of the visibility form" do
      phase.settings.find_by(key: switch_key).update!(value: "active")
      sections = described_class.available_sections(type, phase: phase.reload)
      groups = helper.evaluation_visibility_subgroups(sections).to_h { |group| [group[:key], group[:sections]] }

      expect(helper.evaluation_section_tabs("open_answer_themes")).to eq "ai"
      expect(groups["ai"]).to eq %w[key_findings ai_questions open_answer_themes]
      expect(groups["stats"]).not_to include("open_answer_themes")
    end

    it "labels the PDF option and describes it" do
      expect(I18n.t("adm.projekts.projekts.evaluation.pdf_options.sections.open_answer_themes", locale: :de))
        .to eq "Themen aus Freitexten"
      expect(I18n.t("adm.projekts.projekts.evaluation.pdf_options.sections.open_answer_themes", locale: :en))
        .to eq "Themes from free texts"
      expect(I18n.exists?("adm.projekts.projekts.evaluation.pdf_options.section_descriptions.open_answer_themes", :de)).to be(true)
    end

    it "defaults the PDF selection to the visible themes of a phase with the switch on" do
      phase.settings.find_by(key: switch_key).update!(value: "active")
      ProjektPhaseEvaluationVisibility.create!(projekt_phase: phase, show_open_answer_themes: true)
      evaluation = instance_double(ProjektEvaluation, phases_data: [{ "phase_id" => phase.id, "phase_type" => type }])

      selection = described_class.defaults_for(evaluation: evaluation, phase_id: phase.id)

      expect(selection.include_section?(phase.id, "open_answer_themes")).to be(true)

      phase.settings.find_by(key: switch_key).update!(value: "")
      selection = described_class.defaults_for(evaluation: evaluation, phase_id: phase.id)

      expect(selection.include_section?(phase.id, "open_answer_themes")).to be(false)
    end
  end
end

require "rails_helper"

describe PdfServices::BudgetInvestmentExporter do
  let(:investment) do
    create(:budget_investment, title: "New bike racks", description: "Covered racks at the station")
  end
  let(:scope) { "adm.projekts.budget_investments.show" }

  def pdf_text(pdf)
    PDF::Reader.new(StringIO.new(pdf.render)).pages.map(&:text).join("\n").gsub(/\s+/, " ")
  end

  def row_pattern(label, value)
    /#{Regexp.escape(label)}:\s*#{Regexp.escape(value.to_s)}/
  end

  describe "#call" do
    context "with an undecided investment and no explicit projekt phase" do
      it "returns a Prawn document that renders as a PDF" do
        pdf = described_class.new(investment).call

        expect(pdf).to be_a(Prawn::Document)
        expect(pdf.render).to start_with("%PDF")
      end

      it "writes the banner title, the description, the meta rows and the valuation block" do
        phase = investment.budget.projekt_phase
        text = pdf_text(described_class.new(investment).call)

        expect(text).to include("New bike racks (#{investment.id})")
        expect(text).to include("Covered racks at the station")
        expect(text).to match(row_pattern(I18n.t("#{scope}.projekt", default: "Projekt"),
                                          "#{phase.projekt.page.title} — #{phase.title}"))
        expect(text).to match(row_pattern(I18n.t("#{scope}.author", default: "Autor"), investment.author.username))
        expect(text).to match(row_pattern(I18n.t("#{scope}.created_at", default: "Eingereicht"),
                                          I18n.l(investment.created_at, format: :long)))
        expect(text).to match(row_pattern(I18n.t("#{scope}.supports", default: "Unterstützung"), "0"))
        expect(text).to include(I18n.t("#{scope}.valuation_title", default: "Bewertung"))
        expect(text).to match(row_pattern(I18n.t("#{scope}.feasibility", default: "Kriterien"),
                                          Budget::Investment.human_attribute_name("feasibility_undecided")))
        expect(text).to match(row_pattern(I18n.t("#{scope}.valuation_finished", default: "Bewertung beendet"), "Nein"))
        expect(text).to match(row_pattern(I18n.t("#{scope}.selected", default: "Ausgewählt"), "Nein"))
        expect(text).to match(row_pattern(I18n.t("#{scope}.winner", default: "Gewinner"), "Nein"))
      end
    end

    context "with a finished valuation, a price and a winning investment" do
      before do
        investment.update_columns(feasibility: "feasible", valuation_finished: true, price: 1500,
                                  selected: true, winner: true,
                                  valuator_explanation: "<p>Needs a building permit</p>")
      end

      it "shows the decision, the price, the explanation and the selection flags" do
        text = pdf_text(described_class.new(investment.reload, investment.budget.projekt_phase).call)

        expect(text).to match(row_pattern(I18n.t("#{scope}.feasibility", default: "Kriterien"),
                                          Budget::Investment.human_attribute_name("feasibility_feasible")))
        expect(text).to match(row_pattern(I18n.t("#{scope}.price", default: "Preis"), investment.formatted_price))
        expect(text).to match(row_pattern(I18n.t("#{scope}.valuation_finished", default: "Bewertung beendet"), "Ja"))
        expect(text).to match(row_pattern(I18n.t("#{scope}.explanation", default: "Begründung"),
                                          "Needs a building permit"))
        expect(text).to match(row_pattern(I18n.t("#{scope}.selected", default: "Ausgewählt"), "Ja"))
        expect(text).to match(row_pattern(I18n.t("#{scope}.winner", default: "Gewinner"), "Ja"))
      end
    end

    it "shows the review result in a row of its own" do
      investment.update_columns(valuator_explanation: "<p>Meets the criteria</p>",
                                review_result: "<p>Built in spring</p>")

      text = pdf_text(described_class.new(investment.reload, investment.budget.projekt_phase).call)

      expect(text).to include("Meets the criteria")
      label = Budget::Investment.human_attribute_name(:review_result)
      expect(text).to match(row_pattern(label, "Built in spring"))
    end

    context "with the optional form features of the projekt phase switched on" do
      before do
        investment.update_columns(on_behalf_of: "Neighbourhood club", video_url: "https://example.org/watch?v=abc",
                                  implementation_contribution: "We bring the tools",
                                  user_cost_estimate: "about 2000 euros")

        %w[form.enable_external_video form.show_implementation_option_fields form.show_user_cost_estimate].each do |key|
          investment.budget.projekt_phase.settings.find_or_initialize_by(key: "feature.#{key}").update!(value: "active")
        end
      end

      it "adds the additional rows" do
        phase = ProjektPhase.find(investment.budget.projekt_phase_id)
        text = pdf_text(described_class.new(investment.reload, phase).call)

        expect(text).to match(row_pattern(I18n.t("#{scope}.on_behalf_of", default: "Im Namen von"),
                                          "Neighbourhood club"))
        expect(text).to match(row_pattern(I18n.t("#{scope}.video_url", default: "Video"),
                                          "https://example.org/watch?v=abc"))
        expect(text).to match(row_pattern(
                                I18n.t("#{scope}.implementation_performer", default: "Umsetzung durch"),
                                I18n.t("adm.attribute_editor.budget/investment.implementation_performer_label_options.user",
                                       default: "user")
                              ))
        expect(text).to match(row_pattern(I18n.t("#{scope}.implementation_contribution", default: "Eigenbeitrag"),
                                          "We bring the tools"))
        expect(text).to match(row_pattern(I18n.t("#{scope}.user_cost_estimate", default: "Kostenschätzung"),
                                          "about 2000 euros"))
      end

      it "leaves them out while the features are off" do
        ProjektPhaseSetting.where(projekt_phase_id: investment.budget.projekt_phase_id).update_all(value: "")
        phase = ProjektPhase.find(investment.budget.projekt_phase_id)
        text = pdf_text(described_class.new(investment.reload, phase).call)

        expect(text).not_to include("https://example.org/watch?v=abc")
        expect(text).not_to include("We bring the tools")
        expect(text).not_to include("about 2000 euros")
        expect(text).to match(row_pattern(I18n.t("#{scope}.on_behalf_of", default: "Im Namen von"),
                                          "Neighbourhood club"))
      end
    end
  end
end

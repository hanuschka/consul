require "rails_helper"

# Budget proposals and reports are written in the same sheet as proposals and
# ideas: one form, the parts each module switches on.
describe "The sheet form for budget proposals and reports", type: :request do
  let(:user) { create(:user) }

  def sheet_text(key, **options)
    I18n.t("custom.user_resources.sheet.#{key}", **options)
  end

  def form
    Capybara.string(response.body).find("main.user-resources-form.-sheet")
  end

  def sheet_texts
    JSON.parse(form["data-sheet-texts"])
  end

  before do
    InvisibleCaptcha.timestamp_enabled = false
    login_as(user)
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  describe "budget proposals" do
    let(:budget) { create(:budget, :with_heading, :accepting_now) }
    let(:projekt_phase) { budget.projekt_phase }

    def switch_on(feature)
      projekt_phase.settings.find_or_initialize_by(key: "feature.#{feature}").update!(value: "active")
    end

    before do
      Setting["process.budgets"] = true
      projekt_phase.projekt.update!(activated: true)
      switch_on("resource.users_can_create_investment_proposals")
    end

    it "shows the sheet with its checklist and the tile of the budget list" do
      get new_budget_investment_path(budget)

      expect(form).to have_css(".user-resources-form--banner-editor.-budget-investment")
      expect(form).to have_css("#sheet_field_title[data-sheet-field='title']")
      # The tile carries the class of the saved card, "budget/investment-list-item".
      expect(form).to have_css("aside.dt-sheet-side li.resource-item[class*='budget/investment-list-item']")
      expect(form).to have_css(".dt-checklist", text: sheet_text("checklist.items.title"))
      expect(form).to have_css("input[type='checkbox'][name='budget_investment[resource_terms]']")
      expect(form).not_to have_css("select")
      expect(response.body).to include("<title>#{I18n.t("custom.budgets.investments.form.start_new")}")
    end

    it "offers staff the card for filing for somebody else, with the fields of a budget proposal" do
      login_as(create(:administrator).user)

      get new_budget_investment_path(budget)

      card = form.find(".js-sheet-side > .dt-checklist + details.dt-behalf:not([open])")

      %w[on_behalf_of on_behalf_of_company_name on_behalf_of_email].each do |field|
        expect(card).to have_css("label[for='budget_investment_#{field}']", visible: :all)
        expect(card).to have_css("input.dt-input[name='budget_investment[#{field}]']", visible: :all)
      end
    end

    it "offers the cost estimate and who carries it out as fields of the sheet" do
      switch_on("form.show_user_cost_estimate")
      switch_on("form.show_implementation_option_fields")

      get new_budget_investment_path(budget)

      expect(form).to have_css("input.dt-input.js-budget-user-cost-estimate-field" \
                               "[name='budget_investment[user_cost_estimate]'][aria-describedby='sheet_cost_hint']")

      chips = form.find("#implementation_performer_selector.js-implementation-performer-choice[role='radiogroup']")
      expect(chips).to have_css("label", count: 2)
      %w[city user].each do |value|
        expect(chips).to have_css("input[type='radio'][name='budget_investment[implementation_performer]']" \
                                  "[value='#{value}']", visible: :all)
      end

      # A new proposal starts with the citizen carrying it out, so the field
      # for the contribution is open from the start.
      expect(chips).to have_css("input[type='radio'][value='user'][checked]", visible: :all)
      expect(chips).to have_css("label.marked[for='implementation_performer_selector_user']")
      reveal = form.find(".js-sheet-reveal[data-reveal-when='implementation_performer_selector_user']")
      expect(reveal).to have_css("input.dt-input[name='budget_investment[implementation_contribution]']")
    end

    it "keeps the field for the contribution closed while the city carries the proposal out" do
      switch_on("form.show_implementation_option_fields")
      investment = create(:budget_investment, heading: budget.heading, author: user, implementation_performer: "city")

      get edit_budget_investment_path(budget, investment)

      reveal = form.find(".js-sheet-reveal[data-reveal-when='implementation_performer_selector_user']",
                         visible: :all)
      expect(reveal[:hidden]).not_to be_nil
    end

    it "leaves both fields out when the phase does not ask for them" do
      get new_budget_investment_path(budget)

      expect(form).not_to have_css("[name='budget_investment[user_cost_estimate]']", visible: :all)
      expect(form).not_to have_css("#implementation_performer_selector", visible: :all)
    end

    it "shows the message at the field when the title is missing" do
      post budget_investments_path(budget), params: {
        budget_investment: {
          resource_terms: "1",
          translations_attributes: {
            "0" => { locale: I18n.default_locale, title: "", description: "Mehr Bänke am Weiher." }
          }
        }
      }

      expect(form).to have_css("#sheet_field_title #sheet_error_title", text: sheet_text("errors.title_blank"))
    end

    it "leads the edit page back to the proposal it changes" do
      investment = create(:budget_investment, heading: budget.heading, author: user)

      get edit_budget_investment_path(budget, investment)

      expect(form).to have_css("a.back.dt-back-link[href='#{budget_investment_path(budget, investment)}']",
                               text: sheet_text("edit.back"))
      expect(form).to have_css("input.js-user-resource-submit[value='#{sheet_text("edit.submit_button")}']")
    end
  end

  describe "reports" do
    let!(:category) { create(:deficiency_report_category, name: "Streets", color: "#c62828", icon: "road") }
    let!(:subcategory) { create(:deficiency_report_subcategory, category: category, name: "Potholes") }

    before do
      Setting["process.deficiency_reports"] = true
      Setting["deficiency_reports.show_map"] = true
      Setting["deficiency_reports.map_location_required"] = true
    end

    it "marks the description optional, because a report can do without one" do
      get new_deficiency_report_path

      expect(form).to have_css("#sheet_field_description label.dt-label .dt-optional")
      expect(form).not_to have_css("#sheet_field_description textarea[aria-required]", visible: :all)
    end

    it "offers staff the card for filing for somebody else, with the fields of a report" do
      login_as(create(:administrator).user)

      get new_deficiency_report_path

      card = form.find(".js-sheet-side > .dt-checklist + details.dt-behalf:not([open])")

      %w[on_behalf_of on_behalf_of_company_name on_behalf_of_email].each do |field|
        expect(card).to have_css("label[for='deficiency_report_#{field}']", visible: :all)
        expect(card).to have_css("input.dt-input[name='deficiency_report[#{field}]']", visible: :all)
      end
    end

    it "has no card for filing for somebody else for citizens" do
      get new_deficiency_report_path

      expect(form).to have_css("aside.dt-sheet-side .dt-checklist")
      expect(form).not_to have_css(".dt-behalf", visible: :all)
      expect(form).not_to have_css(".js-sheet-behalf-slot", visible: :all)
    end

    it "shows the sheet and leads back to the list of reports" do
      get new_deficiency_report_path

      expect(form).to have_css(".user-resources-form--banner-editor.-deficiency-report")
      expect(form).to have_css("aside.dt-sheet-side li.resource-item.deficiency_report-list-item")
      expect(form).to have_css("a.back.dt-back-link[href='#{deficiency_reports_path}']")
      expect(form).not_to have_css("select.js-user-resource-select-category")
    end

    it "offers the categories as chips and the subcategories waiting for their category" do
      get new_deficiency_report_path

      categories = form.find("#sheet_field_category #deficiency_report_category_selector[role='radiogroup']")
      expect(categories).to have_css("input[type='radio'][name='deficiency_report[deficiency_report_category_id]']" \
                                     "[value='#{category.id}']", visible: :all)
      expect(categories).to have_css("label.projekt-label.js-map-change-feature-style[data-feature-color='#c62828']",
                                     text: "Streets")
      # One label per chip; the form builder must not add one named after the column.
      expect(categories).to have_css("label", count: 1)

      subcategories = form.find("#deficiency_report_subcategory_selector.js-sheet-subcategories", visible: :all)
      expect(subcategories[:hidden]).not_to be_nil
      expect(subcategories).to have_css("input[type='radio'][name='deficiency_report[deficiency_report_subcategory_id]']" \
                                        "[value='#{subcategory.id}'][data-category-id='#{category.id}']",
                                        visible: :all)
    end

    it "warns in a window when a category is chosen that asks for it" do
      category.update!(warning_text: "<p>Bei Gefahr bitte die Polizei rufen.</p>")

      get new_deficiency_report_path

      popup_id = ActionView::RecordIdentifier.dom_id(category, :warning_popup)
      expect(form).to have_css("input[type='radio'][data-warning-popup='#{popup_id}']", visible: :all)

      window = form.find("dialog.dt-poll-gate.js-dt-window.-warning##{popup_id}", visible: :all)
      expect(window["aria-labelledby"]).to eq "#{popup_id}-title"
      expect(window).to have_css("h2##{popup_id}-title", text: "Streets", visible: :all)
      expect(window).to have_css(".dt-poll-gate--content", text: "Bei Gefahr bitte die Polizei rufen.", visible: :all)
      expect(window).to have_css("button.js-dt-window-close", text: I18n.t("custom.notices.understood"),
                                                               visible: :all)
      expect(window).to have_css("button.js-dt-window-close[aria-label='#{I18n.t("custom.polls.detail.gate.close")}']",
                                 visible: :all)
      expect(form).to have_no_css(".reveal")
    end

    it "keeps the warning below the categories, shown once the category is chosen" do
      category.update!(warning_text: "<p>Bei Gefahr bitte die Polizei rufen.</p>")

      get new_deficiency_report_path

      warning = form.find("#sheet_field_category .js-category-warning.dt-notice.-warning" \
                          "[data-category-id='#{category.id}']", visible: :all)
      expect(warning[:hidden]).not_to be_nil
      expect(warning).to have_text("Bei Gefahr bitte die Polizei rufen.")

      post deficiency_reports_path, params: {
        deficiency_report: { deficiency_report_category_id: category.id }
      }

      warning = form.find("#sheet_field_category .js-category-warning[data-category-id='#{category.id}']")
      expect(warning[:hidden]).to be_nil
    end

    it "has no warning below the categories where no category warns" do
      get new_deficiency_report_path

      expect(form).to have_no_css(".js-category-warning", visible: :all)
      expect(form).to have_no_css("dialog.js-dt-window", visible: :all)
    end

    it "asks for the category and the place before the report can be sent" do
      get new_deficiency_report_path

      expect(sheet_texts["required"]).to eq %w[title category map terms]
      expect(sheet_texts["items"]).to include("category" => sheet_text("checklist.items.category"),
                                              "map" => sheet_text("checklist.items.map"))
      expect(form).to have_css("#sheet_field_map[data-sheet-field='map']",
                               text: I18n.t("custom.user_resources.form.map_location_instructions_mandatory"))
    end

    it "lets the place go when the report needs none" do
      # Switched off in the settings the value is empty; a missing value means required.
      Setting.find_by!(key: "deficiency_reports.map_location_required").update_column(:value, "")

      get new_deficiency_report_path

      expect(sheet_texts["required"]).to eq %w[title category terms]
      expect(form).to have_css("#sheet_field_map",
                               text: I18n.t("custom.user_resources.form.map_location_instructions_optional"))
    end

    it "shows the messages at the category and at the map" do
      post deficiency_reports_path, params: {
        deficiency_report: {
          resource_terms: "1",
          translations_attributes: {
            "0" => { locale: I18n.default_locale, title: "Loch in der Straße", description: "Vor Hausnummer 4." }
          }
        }
      }

      expect(form).to have_css("#deficiency_report_category_selector[aria-invalid='true']" \
                               "[aria-describedby='sheet_error_category']")
      expect(form).to have_css("#sheet_error_category", text: sheet_text("errors.category_blank"))
      expect(form).to have_css("#sheet_field_map #sheet_error_map", text: sheet_text("errors.map_blank"))
    end
  end
end

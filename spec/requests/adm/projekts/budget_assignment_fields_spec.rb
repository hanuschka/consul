require "rails_helper"

describe "Adm assignment fields of a budget", type: :request do
  let(:investment) { create(:budget_investment) }
  let(:budget) { investment.budget }
  let(:projekt_phase) { budget.projekt_phase }
  let(:projekt) { projekt_phase.projekt }
  let(:actor) { create(:administrator).user }
  let(:settings_path) { budget_edit_adm_projekts_phase_path(projekt_phase, anchor: "assignment-fields") }
  let(:assignments_path) do
    adm_projekts_phase_budget_investment_field_assignments_path(projekt_phase, investment)
  end
  let(:field) do
    create(:budget_assignment_field, budget: budget, name: "Department", value_names: %w[Parks Roads])
  end
  let(:parks) { field.values.first }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(actor)
  end

  def manager_user(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  def create_field(name: "Department", values: %w[Parks Roads])
    values_attributes = values.map { |value| { name: value } }
    post adm_projekts_phase_budget_assignment_fields_path(projekt_phase),
         params: { budget_assignment_field: { name: name, values_attributes: values_attributes }}
  end

  def assign(value_id)
    patch assignments_path, params: { field_assignments: { field.id.to_s => value_id.to_s }},
                            headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  def html
    Capybara.string(response.body)
  end

  describe "managing the fields" do
    it "creates a field with its values, empty lines are left out" do
      create_field(values: ["Parks", "", "Roads"])

      expect(response).to redirect_to settings_path
      expect(budget.assignment_fields.first.name).to eq "Department"
      expect(budget.assignment_fields.first.values.map(&:name)).to eq %w[Parks Roads]

      get settings_path
      expect(html).to have_css "#assignment-fields td", text: "Parks, Roads"
    end

    it "shows the form again when the name is missing or a value is there twice" do
      create_field(name: "", values: %w[Parks parks])

      expect(response).to have_http_status(:unprocessable_entity)
      expect(html).to have_css ".kern-error", count: 2
      expect(budget.assignment_fields).to be_empty
    end

    it "offers and accepts no seventh field" do
      create_list(:budget_assignment_field, 6, budget: budget)

      get settings_path
      expect(html).to have_no_link href: new_adm_projekts_phase_budget_assignment_field_path(projekt_phase)

      get new_adm_projekts_phase_budget_assignment_field_path(projekt_phase)
      expect(response).to redirect_to settings_path

      expect { create_field }.not_to change(Budget::AssignmentField, :count)
      expect(html).to have_css "[role='alert']", text: /6/
    end

    it "warns with the number of proposals before a field or a value is deleted" do
      investment.update_field_assignments({ field.id.to_s => parks.id.to_s })

      get settings_path
      expect(html.find("#assignment-fields [data-turbo-confirm]")["data-turbo-confirm"])
        .to eq I18n.t("adm.projekts.phases.budget_edit.assignment_fields.confirm_used",
                      name: "Department", count: 1)

      get edit_adm_projekts_phase_budget_assignment_field_path(projekt_phase, field)
      questions = html.all("[data-adm-nested-fields-confirm-param]")
                      .map { |button| button["data-adm-nested-fields-confirm-param"] }
      expect(questions).to eq [I18n.t("adm.projekts.budget_assignment_fields.value_fields.confirm_used",
                                      name: "Parks", count: 1)]
    end

    it "renames without losing assignments and deletes the field, the proposal stays" do
      investment.update_field_assignments({ field.id.to_s => parks.id.to_s })
      field_path = adm_projekts_phase_budget_assignment_field_path(projekt_phase, field)

      patch field_path, params: { budget_assignment_field: {
        name: "Office", values_attributes: [{ id: parks.id, name: "Green areas" }]
      }}
      expect(response).to redirect_to settings_path
      expect(investment.reload.assigned_value(field.reload).name).to eq "Green areas"

      delete field_path
      expect(response).to redirect_to settings_path
      expect(budget.assignment_fields.reload).to be_empty
      expect(investment.reload.field_assignments).to be_empty
    end

    it "opens a field to valuators only when asked to, and the list of fields tells so" do
      get edit_adm_projekts_phase_budget_assignment_field_path(projekt_phase, field)
      label = I18n.t("adm.projekts.budget_assignment_fields.form.editable_by_valuators_label")
      expect(html).to have_field label, unchecked: true
      get settings_path
      expect(html).to have_css "#assignment-fields td", exact_text: I18n.t("shared.false")

      patch adm_projekts_phase_budget_assignment_field_path(projekt_phase, field),
            params: { budget_assignment_field: { editable_by_valuators: "1" }}

      expect(field.reload).to be_editable_by_valuators
      get settings_path
      expect(html).to have_css "#assignment-fields td", exact_text: I18n.t("shared.true")
    end

    it "does not reach the fields of another budget" do
      foreign = create(:budget_assignment_field)

      expect { delete adm_projekts_phase_budget_assignment_field_path(projekt_phase, foreign) }
        .to raise_error ActiveRecord::RecordNotFound
      expect(Budget::AssignmentField).to exist(foreign.id)
    end
  end

  describe "assigning values on the page of the proposal" do
    let(:url) { adm_projekts_phase_budget_investment_path(projekt_phase, investment) }

    it "offers the values, saves the choice and clears it again" do
      field
      get url
      expect(html).to have_select "Department", options: ["", "Parks", "Roads"].map { |option|
        option.presence || I18n.t("adm.projekts.budget_investments.field_assignments.without_value")
      }

      assign(parks.id)
      expect(response).to have_http_status(:ok)
      expect(investment.reload.assigned_value(field)).to eq parks

      assign("")
      expect(investment.reload.assigned_value(field)).to be_nil
    end

    it "shows no section without fields" do
      get url

      expect(response.body).not_to include I18n.t("adm.projekts.budget_investments.field_assignments.title")
    end

    it "tells when the chosen value has been deleted in the meantime" do
      gone = field.values.second.destroy!

      assign(gone.id)

      expect(response.body)
        .to include I18n.t("adm.projekts.budget_investments.field_assignments.value_missing")
      expect(investment.reload.field_assignments).to be_empty
    end

    it "works for a hidden proposal" do
      investment.hide

      assign(parks.id)

      expect(Budget::Investment.with_hidden.find(investment.id).assigned_value(field)).to eq parks
    end
  end

  describe "the proposal overview" do
    let!(:unassigned) { create(:budget_investment, heading: investment.heading) }

    before { investment.update_field_assignments({ field.id.to_s => parks.id.to_s }) }

    it "has a column with the value and a filter" do
      get budget_investments_adm_projekts_phase_path(projekt_phase)

      expect(html).to have_css "td[data-field='assignment_field_#{field.id}']", text: "Parks", count: 1
      expect(html).to have_css "th", text: "Department"

      get budget_investments_adm_projekts_phase_path(projekt_phase,
                                                     "assignment_field_#{field.id}" => ["none"])
      expect(response.body).to include unassigned.title
      expect(response.body).not_to include investment.title
    end

    it "exports what the filter shows, with the value" do
      get budget_investments_adm_projekts_phase_path(projekt_phase,
                                                     format: :csv,
                                                     "assignment_field_#{field.id}" => [parks.id])

      rows = CSV.parse(response.body.delete_prefix("\uFEFF"), headers: true, col_sep: ";")
      expect(rows.map { |row| row["Department"] }).to eq ["Parks"]
    end
  end

  describe "who may do what" do
    def expect_refusal
      create_field(name: "Other")
      expect(response).to redirect_to root_path
      assign(parks.id)
      expect(response).to redirect_to root_path
      delete adm_projekts_phase_budget_assignment_field_path(projekt_phase, field)
      expect(response).to redirect_to root_path

      expect(budget.assignment_fields.reload).to eq [field]
      expect(investment.reload.field_assignments).to be_empty
    end

    before { field }

    context "as a manager of the project" do
      let(:actor) { manager_user(:manage) }

      it "may create fields and assign values" do
        expect { create_field(name: "Other") }.to change { budget.assignment_fields.count }.by(1)

        assign(parks.id)
        expect(investment.reload.assigned_value(field)).to eq parks
      end
    end

    context "as a manager who may only moderate" do
      let(:actor) { manager_user(:moderate) }

      it("is refused") { expect_refusal }
    end

    context "as a manager of another project" do
      let(:actor) { create(:projekt_manager).user }

      it("is refused") { expect_refusal }
    end

    context "as a citizen" do
      let(:actor) { create(:user) }

      it("is refused") { expect_refusal }
    end

    context "as the assigned valuator" do
      let(:valuator) { create(:valuator) }
      let(:actor) { valuator.user }

      before { investment.valuators << valuator }

      it "is refused, but sees the value when reviewing" do
        expect_refusal
        investment.update_field_assignments({ field.id.to_s => parks.id.to_s })

        get edit_adm_valuation_investment_path(investment)

        expect(response).to have_http_status(:ok)
        expect(html).to have_css "dl div", text: /Department\s+Parks/
        expect(html).to have_no_select "Department"
      end
    end
  end
end

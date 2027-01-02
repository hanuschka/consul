require "rails_helper"

describe "Assignment fields a valuator may change", type: :request do
  let(:investment) { create(:budget_investment, title: "Benches by the pond") }
  let(:budget) { investment.budget }
  let(:valuator) { create(:valuator) }
  let(:actor) { valuator.user }
  let!(:progress) do
    create(:budget_assignment_field, budget: budget, name: "Progress", value_names: %w[Started Waiting],
                                     editable_by_valuators: true)
  end
  let!(:department) do
    create(:budget_assignment_field, budget: budget, name: "Department", value_names: %w[Parks])
  end
  let(:waiting) { progress.values.last }
  let(:page_url) { edit_adm_valuation_investment_path(investment) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    set_setting("process.budgets", "true")
    investment.valuators << valuator
    login_as(actor)
  end

  def html
    Capybara.string(response.body)
  end

  def choose(field, value_id, frame: nil)
    patch adm_valuation_investment_field_values_path(investment),
          params: { field_assignments: { field.id.to_s => value_id.to_s }},
          headers: { "Accept" => "text/vnd.turbo-stream.html", "Turbo-Frame" => frame }.compact
  end

  def open_dialog
    get edit_adm_valuation_investment_field_values_path(investment),
        headers: { "Turbo-Frame" => "adm_list_dialog" }
  end

  def value_of(field)
    investment.reload.assigned_value(field)
  end

  describe "on the page of the proposal" do
    it "offers the open field and shows the other one for reading only" do
      investment.update_field_assignments({ department.id.to_s => department.values.first.id.to_s })

      get page_url

      expect(html).to have_select "Progress", options: [without_value, "Started", "Waiting"]
      expect(html).to have_no_select "Department"
      expect(html).to have_css "dl div", text: /Department\s+Parks/
    end

    it "sets, changes and clears the value" do
      choose(progress, progress.values.first.id)
      expect(response.body).to include I18n.t("adm.attribute.update.success")
      expect(value_of(progress).name).to eq "Started"

      choose(progress, waiting.id)
      expect(value_of(progress)).to eq waiting

      choose(progress, "")
      expect(value_of(progress)).to be_nil
    end

    it "stays possible after the valuation is finished, and changes nothing else" do
      investment.update!(feasibility: "feasible", valuation_finished: true)
      before = investment.reload.attributes

      expect { choose(progress, waiting.id) }.not_to have_enqueued_mail

      expect(value_of(progress)).to eq waiting
      expect(investment.attributes).to eq before
    end

    it "tells when the value has been deleted in the meantime" do
      waiting.destroy!

      choose(progress, waiting.id)

      expect(response.body)
        .to include I18n.t("adm.projekts.budget_investments.field_assignments.value_missing")
      expect(value_of(progress)).to be_nil
    end
  end

  describe "in the list" do
    it "shows the open fields with their value and a link to change them" do
      investment.update_field_assignments({ progress.id.to_s => waiting.id.to_s })

      get adm_valuation_root_path

      expect(html).to have_css "#field_values_budget_investment_#{investment.id}", text: /Progress:\s+Waiting/
      expect(html).to have_link href: edit_adm_valuation_investment_field_values_path(investment)
      expect(html).to have_no_css "table", text: "Department"
    end

    it "has no column as long as no field is open" do
      progress.update!(editable_by_valuators: false)

      get adm_valuation_root_path

      expect(response.body).to include investment.title
      expect(html).to have_no_css "th", text: fields_title
      expect(html).to have_no_css "dialog"
    end

    it "leaves the cell of a proposal from a budget without open fields empty" do
      other = create(:budget_investment, title: "Trees in the yard")
      other.valuators << valuator

      get adm_valuation_root_path

      expect(html).to have_css "#field_values_budget_investment_#{investment.id}"
      expect(html).to have_no_css "#field_values_budget_investment_#{other.id}"
      expect(html.find("#budget_investment_#{other.id}")).to have_css "td", count: 7
    end

    it "asks the database no more often for more proposals" do
      few = count_queries { get adm_valuation_root_path }
      create_list(:budget_investment, 3, heading: investment.heading).each do |proposal|
        proposal.valuators << valuator
        proposal.update_field_assignments({ progress.id.to_s => waiting.id.to_s })
      end

      expect(count_queries { get adm_valuation_root_path }).to be <= few + 2
    end

    it "opens the dialog and draws the cell again after saving" do
      open_dialog
      expect(html).to have_select "Progress"
      expect(html).to have_no_select "Department"

      choose(progress, waiting.id, frame: "adm_list_dialog")
      expect(response.body).to include "target=\"field_values_budget_investment_#{investment.id}\""
      expect(response.body).to match(/Progress:<\/span>\s+Waiting/)
    end

    it "keeps the dialog open when nothing could be saved" do
      waiting.destroy!

      choose(progress, waiting.id, frame: "adm_list_dialog")

      expect(response).to have_http_status(:unprocessable_entity)
      expect(html).to have_css "turbo-frame#adm_list_dialog form"
    end

    it "leads to the proposal when the address is opened on its own" do
      get edit_adm_valuation_investment_field_values_path(investment)

      expect(response).to redirect_to page_url
    end
  end

  describe "a field that is not open" do
    it "cannot be set by a request sent by hand, not even along with an open one" do
      patch adm_valuation_investment_field_values_path(investment),
            params: { field_assignments: { progress.id.to_s => waiting.id.to_s,
                                           department.id.to_s => department.values.first.id.to_s }},
            headers: { "Accept" => "text/vnd.turbo-stream.html" }

      expect(response.body).to include I18n.t("adm.valuation.field_values.not_editable")
      expect(investment.reload.field_assignments).to be_empty
    end

    it "is refused once it has been closed again" do
      progress.update!(editable_by_valuators: false)

      choose(progress, waiting.id)

      expect(response.body).to include I18n.t("adm.valuation.field_values.not_editable")
      expect(value_of(progress)).to be_nil
    end

    it "is not reached in another budget" do
      foreign = create(:budget_assignment_field, value_names: %w[Other], editable_by_valuators: true)

      choose(foreign, foreign.values.first.id)

      expect(Budget::FieldAssignment.where(field: foreign)).to be_empty
    end
  end

  describe "who may do it" do
    def expect_refusal
      choose(progress, waiting.id)

      expect(response).to redirect_to root_path
      expect(value_of(progress)).to be_nil

      open_dialog
      expect(response).to have_http_status(:forbidden)
    end

    context "as a valuator the proposal is not assigned to" do
      let(:actor) { create(:valuator).user }

      it("is refused") { expect_refusal }
    end

    context "as a member of the assigned group" do
      let(:group) { ValuatorGroup.create!(name: "Building office") }
      let(:actor) { create(:valuator, valuator_group: group).user }

      it "may set the value" do
        investment.valuator_groups << group

        choose(progress, waiting.id)

        expect(value_of(progress)).to eq waiting
      end
    end

    context "as a member of another group" do
      let(:actor) { create(:valuator, valuator_group: ValuatorGroup.create!(name: "Parks office")).user }

      it "is refused" do
        investment.valuator_groups << ValuatorGroup.create!(name: "Building office")

        expect_refusal
      end
    end

    context "as a citizen" do
      let(:actor) { create(:user) }

      it("is refused") { expect_refusal }
    end
  end

  def without_value
    I18n.t("adm.projekts.budget_investments.field_assignments.without_value")
  end

  def fields_title
    I18n.t("adm.projekts.budget_investments.field_assignments.title")
  end

  def count_queries(&block)
    count = 0
    counter = lambda do |*, payload|
      count += 1 unless payload[:name].in?(["SCHEMA", "TRANSACTION"]) || payload[:cached]
    end
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
    count
  end
end

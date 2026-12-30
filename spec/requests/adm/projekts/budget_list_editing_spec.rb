require "rails_helper"

describe "Changing values in the list of budget proposals", type: :request do
  let(:budget) { create(:budget, :with_heading) }
  let(:projekt_phase) { budget.projekt_phase }
  let!(:first) { create(:budget_investment, heading: budget.heading, title: "Benches by the pond") }
  let!(:second) { create(:budget_investment, heading: budget.heading, title: "Trees in the yard") }
  let!(:third) { create(:budget_investment, heading: budget.heading, title: "Lights in the park") }
  let(:frame) { { "Turbo-Frame" => "budget_list_dialog" } }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(create(:administrator).user)
  end

  def budget_phase(kind)
    budget.phases.where.not(kind: kind).update_all(enabled: false)
    budget.phases.where(kind: kind).update_all(enabled: true, starts_at: 1.week.ago, ends_at: 1.week.from_now)
  end

  def open_form(investment, part)
    get edit_adm_projekts_phase_budget_investment_values_path(projekt_phase, investment, part: part),
        headers: frame
  end

  def save(investment, part, **fields)
    patch adm_projekts_phase_budget_investment_values_path(projekt_phase, investment, part: part),
          params: fields, headers: frame.merge("Accept" => "text/vnd.turbo-stream.html")
  end

  def pencils(investment, part)
    get budget_investments_adm_projekts_phase_path(projekt_phase)

    Nokogiri::HTML(response.body)
            .css("#budget_investment_#{investment.id} a.adm-table-people__edit[href*='part=#{part}']")
  end

  def text_of(key, **)
    I18n.t("adm.projekts.#{key}", **)
  end

  describe "criteria" do
    let(:result) { { feasibility: "feasible", valuator_explanation: "Fits", valuation_finished: "1" } }

    before { budget_phase("accepting") }

    it "is locked until proposals can be handed in" do
      budget_phase("informing")

      expect(pencils(first, "feasibility")).to be_empty
      save(first, "feasibility", budget_investment: result)
      expect(response).to have_http_status(:unprocessable_entity)
      expect(first.reload.feasibility).to eq "undecided"
    end

    it "saves them with the explanation, updates the row and tells the author once" do
      expect { save(first, "feasibility", budget_investment: result) }
        .to have_enqueued_mail(Mailer, :budget_investment_feasible).once
      expect { save(first, "feasibility", budget_investment: result) }.not_to have_enqueued_mail

      expect(first.reload).to have_attributes(feasibility: "feasible", valuation_finished: true,
                                              valuator_explanation: "Fits")
      expect(response.body).to include("feasibility_value_budget_investment_#{first.id}",
                                       "valuation_finished_value_budget_investment_#{first.id}")
    end

    it "shows the form again when the explanation is missing" do
      save(first, "feasibility", budget_investment: { feasibility: "unfeasible", valuator_explanation: "",
                                                      valuation_finished: "1" })

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.media_type).to eq "text/html"
      expect(response.body).to include("kern-alert--danger")
      expect(first.reload.feasibility).to eq "undecided"
    end

    it "says whether the author will get an email" do
      open_form(first, "feasibility")
      expect(response.body).to include(text_of("budget_investment_values.edit.email_hint.feasibility"))

      first.update_column(:email_on_feasibility_sent_at, 1.day.ago)
      open_form(first, "feasibility")
      expect(response.body).to include(text_of("budget_investment_values.edit.email_hint.feasibility_sent"))
    end

    it "offers the price as soon as a proposal meets the criteria" do
      expect(pencils(first, "pricing")).to be_empty

      save(first, "feasibility", budget_investment: result)

      expect(response.body).to include("price_cell_budget_investment_#{first.id}", "part=pricing")
    end
  end

  describe "selection" do
    it "is locked until the selection is open" do
      budget_phase("accepting")

      expect(pencils(first, "selection")).to be_empty
      open_form(first, "selection")
      expect(response.body).to include(text_of("budget_investment_values.edit.locked"))

      save(first, "selection", budget_investment: { selected: "true" })
      expect(response).to have_http_status(:unprocessable_entity)
      expect(first.reload).not_to be_selected
    end

    it "is saved like on the proposal page, with the email to the author" do
      budget_phase("publishing_prices")
      first.update_columns(feasibility: "feasible", valuation_finished: true)

      expect(pencils(first, "selection").size).to eq 1
      expect { save(first, "selection", budget_investment: { selected: "true" }) }
        .to have_enqueued_mail(Mailer, :budget_investment_selected)
      expect(first.reload).to be_selected
      expect(response.body).to include("selected_value_budget_investment_#{first.id}")
    end
  end

  it "saves the price and takes nothing that belongs to another part" do
    budget_phase("valuating")

    save(first, "pricing", budget_investment: { price: 1200, selected: "true", title: "Something else" })

    expect(first.reload).to have_attributes(price: 1200, selected: false, title: "Benches by the pond")
    expect(response.body).to include(first.formatted_price)
  end

  it "knows no other parts" do
    save(first, "winner", budget_investment: { winner: "true" })

    expect(response).to have_http_status(:not_found)
    expect(first.reload).not_to be_winner
  end

  describe "assignment fields" do
    let!(:department) do
      create(:budget_assignment_field, budget: budget, name: "Department",
                                       value_names: ["Parks & Trees", "Roads"])
    end
    let!(:channel) do
      create(:budget_assignment_field, budget: budget, name: "Channel", value_names: %w[Online Letter])
    end
    let(:parks) { department.values.first }
    let(:roads) { department.values.second }
    let(:letter) { channel.values.second }

    def set_values(*investments, **choices)
      post adm_projekts_phase_budget_field_values_path(projekt_phase),
           params: { investment_ids: investments.map(&:id).join(","), shown_ids: first.id.to_s, **choices },
           headers: frame.merge("Accept" => "text/vnd.turbo-stream.html")
    end

    def values_of(investment)
      Budget::FieldAssignment.where(investment: investment).map(&:value)
    end

    it "changes the fields of one proposal and shows the names escaped" do
      expect(pencils(first, "field_assignments").size).to eq 2

      save(first, "field_assignments", field_assignments: { department.id => parks.id })

      expect(values_of(first)).to eq [parks]
      expect(response.body).to include("Parks &amp; Trees")
    end

    it "sets a field for several proposals and leaves the others as they were" do
      first.update_field_assignments(department.id.to_s => roads.id, channel.id.to_s => letter.id)
      second.update_field_assignments(department.id.to_s => parks.id)

      set_values(first, second, field_assignments: { department.id => parks.id, channel.id => "" })

      expect(values_of(first)).to contain_exactly(parks, letter)
      expect(values_of(second)).to eq [parks]
      expect(values_of(third)).to be_empty
      expect(response.body)
        .to include("assignment_field_#{department.id}_value_budget_investment_#{first.id}")
      expect(response.body).not_to include("assignment_field_#{channel.id}_value")
      expect(response.body).to include(text_of("budget_field_values.create.success", count: 1))
    end

    it "empties a field for several proposals" do
      first.update_field_assignments(department.id.to_s => roads.id, channel.id.to_s => letter.id)

      set_values(first, second, field_assignments: { department.id => "none" })

      expect(values_of(first)).to eq [letter]
      expect(values_of(second)).to be_empty
    end

    it "asks for a value and refuses one that is gone or belongs to another field" do
      set_values(first, field_assignments: { department.id => "" })
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include(text_of("budget_field_values.create.no_values"))

      set_values(first, field_assignments: { department.id => letter.id })
      expect(response).to have_http_status(:unprocessable_entity)
      expect(values_of(first)).to be_empty
    end

    it "leaves proposals of another budget alone" do
      foreign = create(:budget_investment)

      set_values(first, foreign, field_assignments: { department.id => parks.id })

      expect(values_of(first)).to eq [parks]
      expect(values_of(foreign)).to be_empty
    end

    it "takes everything the search and filters of the list show" do
      first.update_field_assignments(department.id.to_s => parks.id)

      get new_adm_projekts_phase_budget_field_values_path(projekt_phase),
          params: { all: "1", "assignment_field_#{department.id}" => [parks.id] }, headers: frame

      expect(response.body).to include(%(name="investment_ids" value="#{first.id}"))
    end

    it "asks the database for nothing more per proposal to draw the pencils" do
      budget_phase("valuating")
      count = lambda do
        queries = 0
        tables = /FROM "(budgets|budget_phases|budget_assignment_|budget_field_)/
        counter = lambda do |*, payload|
          queries += 1 if payload[:sql].match?(tables)
        end
        ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
          get budget_investments_adm_projekts_phase_path(projekt_phase)
        end
        queries
      end
      count.call
      before = count.call
      create_list(:budget_investment, 3, heading: budget.heading)

      expect(count.call).to eq before
    end
  end

  it "gives staff who may only moderate no pencil and saves nothing for them" do
    moderator = create(:projekt_manager)
    create(:projekt_manager_assignment, projekt_manager: moderator, projekt: projekt_phase.projekt,
                                        permissions: ["moderate"])
    login_as(moderator.user)
    budget_phase("valuating")

    expect(pencils(first, "feasibility")).to be_empty
    save(first, "feasibility", budget_investment: { feasibility: "feasible" })
    expect(first.reload.feasibility).to eq "undecided"
  end
end

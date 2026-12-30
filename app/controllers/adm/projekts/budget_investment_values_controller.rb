# Changes one part of a proposal from the list of proposals. The proposal page offers the same parts.
class Adm::Projekts::BudgetInvestmentValuesController < Adm::Projekts::BaseController
  ATTRIBUTES = {
    "feasibility" => %i[feasibility valuator_explanation valuation_finished],
    "pricing" => %i[price price_first_year duration],
    "selection" => %i[selected],
    "field_assignments" => []
  }.freeze

  # The columns that show a part. The price can be set as soon as a proposal meets the criteria, so
  # its cell is drawn again with the criteria.
  COLUMNS = {
    "feasibility" => %i[feasibility valuation_finished],
    "pricing" => %i[price],
    "selection" => %i[selected]
  }.freeze

  before_action :set_investment

  def edit
    return if turbo_frame_request?

    redirect_to adm_projekts_phase_budget_investment_path(@projekt_phase, @investment)
  end

  def update
    if @investment.part_editable?(@part) && save_part
      render turbo_stream: changed_cells
    else
      render :edit, formats: :html, status: :unprocessable_entity
    end
  end

  private

    def set_investment
      @projekt_phase = ProjektPhase.find(params[:phase_id])
      @investment = @projekt_phase.budget.investments.find(params[:budget_investment_id])
      authorize [:adm, :projekts, @investment], :update?, policy_class: Adm::Projekts::BudgetPolicy
      @investment.skip_marked_areas_check = true

      @part = params[:part].to_s
      head :not_found unless ATTRIBUTES.key?(@part)
    end

    def save_part
      return save_field_assignments if @part == "field_assignments"
      return false unless @investment.update(params.expect(budget_investment: ATTRIBUTES[@part]))

      @investment.send_feasibility_email if @part == "feasibility"
      @investment.send_selection_email if @part == "selection"
      true
    end

    def save_field_assignments
      field_ids = @investment.budget.assignment_fields.map { |field| field.id.to_s }
      chosen = params.fetch(:field_assignments, {}).permit(*field_ids).to_h

      @value_missing = !@investment.update_field_assignments(chosen)
      !@value_missing
    end

    def changed_cells
      columns = COLUMNS.fetch(@part) { @investment.budget.assignment_fields }
      streams = columns.map do |column|
        turbo_stream.update(helpers.budget_investment_value_id(@investment, column),
                            html: helpers.budget_investment_value(@investment, column).to_s)
      end

      @part == "feasibility" ? streams << price_cell : streams
    end

    def price_cell
      turbo_stream.update(helpers.dom_id(@investment, :price_cell),
                          partial: "adm/projekts/budget_investment_values/cell",
                          locals: { investment: @investment, projekt_phase: @projekt_phase, can_edit: true,
                                    column: :price, part: :pricing,
                                    label: t("adm.projekts.phases.budget_investments.table.price") })
    end
end

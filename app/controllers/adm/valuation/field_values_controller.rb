# Lets a valuator set the assignment fields opened for valuators, from the list and on the proposal.
class Adm::Valuation::FieldValuesController < Adm::Valuation::BaseController
  before_action :set_investment

  def edit
    redirect_to edit_adm_valuation_investment_path(@investment) unless turbo_frame_request?
  end

  def update
    @problem = save_values

    if !from_list?
      render turbo_stream: turbo_stream.replace(helpers.dom_id(@investment, :field_values_card),
                                                partial: "adm/valuation/field_values/card",
                                                locals: { investment: @investment, problem: @problem,
                                                          saved: @problem.nil? })
    elsif @problem
      render :edit, formats: :html, status: :unprocessable_entity
    else
      render turbo_stream: turbo_stream.update(helpers.dom_id(@investment, :field_values),
                                               partial: "adm/valuation/field_values/values",
                                               locals: { investment: @investment })
    end
  end

  private

    def set_investment
      @investment = Budget::Investment.find(params[:investment_id])
      authorize @investment, :update?, policy_class: Adm::Valuation::BudgetInvestmentPolicy
    end

    # Nothing is saved when one of the fields is no longer open, the valuator would take it for saved.
    def save_values
      field_ids = @investment.budget.valuator_editable_fields.map { |field| field.id.to_s }
      chosen = params.fetch(:field_assignments, {})
      return :not_editable if chosen.keys.empty? || (chosen.keys - field_ids).any?

      :value_missing unless @investment.update_field_assignments(chosen.permit(*field_ids).to_h)
    end

    def from_list?
      turbo_frame_request_id == "adm_list_dialog"
    end
end

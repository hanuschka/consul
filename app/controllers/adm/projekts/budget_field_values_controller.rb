# Sets the assignment fields of a budget for several proposals at once.
class Adm::Projekts::BudgetFieldValuesController < Adm::Projekts::BaseController
  include Adm::SelectedBudgetInvestments

  # Empties a field, while an empty choice leaves it as it is.
  CLEAR = "none".freeze

  before_action :set_budget

  def new
    unless turbo_frame_request?
      return redirect_to budget_investments_adm_projekts_phase_path(@projekt_phase)
    end

    @investment_ids = selected_investments.ids
  end

  def create
    @investment_ids = @budget.investments.where(id: id_list(:investment_ids)).ids
    @error = selection_error
    return render :new, formats: :html, status: :unprocessable_entity if @error

    changed = BudgetInvestments::SetFieldValues.call(@investment_ids, chosen_values)

    render turbo_stream: [*value_streams, flash_stream(t(".success", count: changed))]
  end

  private

    def set_budget
      @projekt_phase = ProjektPhase.find(params[:phase_id])
      @budget = @projekt_phase.budget
      authorize [:adm, :projekts, @budget], :update?, policy_class: Adm::Projekts::BudgetPolicy

      @fields = @budget.assignment_fields.includes(:values)
    end

    # The chosen value per field, nil to empty it.
    def chosen_values
      choices.to_h { |field, choice| [field, field.values.find { |value| value.id.to_s == choice }] }
    end

    def choices
      @fields.index_with { |field| params.dig(:field_assignments, field.id.to_s).to_s }.compact_blank
    end

    def selection_error
      return t(".no_proposals") if @investment_ids.empty?
      return t(".no_values") if choices.empty?

      if choices.any? { |field, choice| choice != CLEAR && chosen_values[field].nil? }
        t("adm.projekts.budget_investments.field_assignments.value_missing")
      end
    end

    def value_streams
      fields = choices.keys

      shown_investments.preload(field_assignments: :value).flat_map do |investment|
        fields.map do |field|
          turbo_stream.update(helpers.budget_investment_value_id(investment, field),
                              html: helpers.budget_investment_value(investment, field).to_s)
        end
      end
    end
end

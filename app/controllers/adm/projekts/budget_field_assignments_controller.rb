class Adm::Projekts::BudgetFieldAssignmentsController < Adm::Projekts::BaseController
  def update
    projekt_phase = ProjektPhase.find(params[:phase_id])
    investment = projekt_phase.budget.investments.with_hidden.find(params[:budget_investment_id])
    authorize [:adm, :projekts, investment], policy_class: Adm::Projekts::BudgetPolicy

    saved = investment.update_field_assignments(chosen_values(investment.budget))

    render turbo_stream: turbo_stream.replace(
      helpers.dom_id(investment, :field_assignments),
      partial: "adm/projekts/budget_investments/field_assignments",
      locals: { investment: investment, projekt_phase: projekt_phase, saved: saved }
    )
  end

  private

    def chosen_values(budget)
      field_ids = budget.assignment_fields.map { |field| field.id.to_s }
      params.fetch(:field_assignments, {}).permit(*field_ids).to_h
    end
end

# The administrator, reviewers and reviewer groups of one proposal, changed from the list of proposals.
class Adm::Projekts::BudgetInvestmentReviewersController < Adm::Projekts::BaseController
  before_action :set_investment

  def edit
    return if turbo_frame_request?

    redirect_to people_adm_projekts_phase_budget_investment_path(@projekt_phase, @investment)
  end

  def update
    if @investment.update(chosen_people)
      render turbo_stream: [
        turbo_stream.update(helpers.dom_id(@investment, :administrator),
                            partial: "adm/projekts/budget_reviewers/administrator_name",
                            locals: { investment: @investment }),
        turbo_stream.update(helpers.dom_id(@investment, :reviewers),
                            partial: "adm/projekts/budget_reviewers/reviewer_names",
                            locals: { investment: @investment })
      ]
    else
      render :edit, formats: :html, status: :unprocessable_entity
    end
  end

  private

    def set_investment
      @projekt_phase = ProjektPhase.find(params[:phase_id])
      budget = @projekt_phase.budget
      @investment = budget.investments.find(params[:budget_investment_id])
      authorize [:adm, :projekts, @investment], :update?, policy_class: Adm::Projekts::BudgetPolicy
      @investment.skip_marked_areas_check = true

      # Somebody who was assigned before leaving the budget stays in the list, saving must not drop them.
      @administrators = budget.administrators.includes(:user).to_a | [@investment.administrator].compact
      @valuators = (budget.valuators.includes(:user).to_a | @investment.valuators.includes(:user))
        .sort_by { |valuator| valuator.description_or_email.to_s.downcase }
      @valuator_groups = ValuatorGroup.order(:name)
    end

    def chosen_people
      {
        administrator: @administrators.find { |admin| admin.id.to_s == params[:administrator_id].to_s },
        valuators: chosen(@valuators, :valuator_ids),
        valuator_groups: chosen(@valuator_groups, :valuator_group_ids)
      }
    end

    def chosen(selectable, key)
      ids = Array(params[key]).map(&:to_s)
      selectable.select { |record| ids.include?(record.id.to_s) }
    end
end

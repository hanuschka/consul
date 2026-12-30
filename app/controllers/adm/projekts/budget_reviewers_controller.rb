# Assigns reviewers and reviewer groups to several proposals of a budget at once.
class Adm::Projekts::BudgetReviewersController < Adm::Projekts::BaseController
  include Adm::SelectedBudgetInvestments

  before_action :set_budget

  def new
    unless turbo_frame_request?
      return redirect_to budget_investments_adm_projekts_phase_path(@projekt_phase)
    end

    @investment_ids = selected_investments.ids
  end

  def create
    investments = @budget.investments.where(id: id_list(:investment_ids)).to_a
    valuators = @valuators.where(id: params[:valuator_ids])
    groups = @valuator_groups.where(id: params[:valuator_group_ids])

    if investments.empty? || (valuators.empty? && groups.empty?)
      @investment_ids = investments.map(&:id)
      @error = t(investments.empty? ? ".no_proposals" : ".no_reviewers")
      return render :new, formats: :html, status: :unprocessable_entity
    end

    changed = BudgetInvestments::AssignReviewers.call(investments, valuators: valuators,
                                                                   valuator_groups: groups)

    render turbo_stream: [*name_streams, flash_stream(t(".success", count: changed))]
  end

  private

    def set_budget
      @projekt_phase = ProjektPhase.find(params[:phase_id])
      @budget = @projekt_phase.budget
      authorize [:adm, :projekts, @budget], :update?, policy_class: Adm::Projekts::BudgetPolicy

      @valuators = @budget.valuators.includes(:user).order("users.email ASC")
      @valuator_groups = ValuatorGroup.order(:name)
    end

    def name_streams
      shown_investments.preload(:valuator_groups, valuators: :user).map do |investment|
        turbo_stream.update(helpers.dom_id(investment, :reviewers),
                            partial: "adm/projekts/budget_reviewers/reviewer_names",
                            locals: { investment: investment })
      end
    end
end

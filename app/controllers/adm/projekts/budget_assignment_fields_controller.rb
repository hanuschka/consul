class Adm::Projekts::BudgetAssignmentFieldsController < Adm::Projekts::BaseController
  before_action :set_budget
  before_action :set_field, only: %i[edit update destroy]

  def new
    unless ::Budget::AssignmentField.available_for?(@budget)
      return redirect_to budget_edit_path, alert: t(".limit_reached", count: ::Budget::AssignmentField::MAX_PER_BUDGET)
    end

    @field = @budget.assignment_fields.new
    @field.values.new
    set_breadcrumbs
  end

  def create
    @field = ::Budget::AssignmentField.new(field_params.merge(budget: @budget))

    # The lock keeps two people from adding the last field at the same time.
    if @budget.with_lock { @field.save }
      redirect_to budget_edit_path, notice: t(".success")
    else
      set_breadcrumbs
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    set_breadcrumbs
  end

  def update
    if @field.update(field_params)
      redirect_to budget_edit_path, notice: t(".success")
    else
      set_breadcrumbs
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @field.destroy!
    redirect_to budget_edit_path, notice: t(".success")
  end

  private

    def set_budget
      @projekt_phase = ProjektPhase.find(params[:phase_id])
      @budget = @projekt_phase.budget || raise(ActiveRecord::RecordNotFound)
      authorize [:adm, :projekts, @budget], :update?
    end

    def set_field
      @field = @budget.assignment_fields.find(params[:id])
    end

    def field_params
      params.require(:budget_assignment_field)
            .permit(:name, :editable_by_valuators, values_attributes: %i[id name _destroy])
    end

    def budget_edit_path
      budget_edit_adm_projekts_phase_path(@projekt_phase, anchor: "assignment-fields")
    end

    def set_breadcrumbs
      @breadcrumbs = [
        { name: @projekt_phase.projekt.page.title,
          url: phases_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.budget_edit.title"), url: budget_edit_path },
        { name: t("adm.projekts.budget_assignment_fields.#{@field.new_record? ? "new" : "edit"}.title") }
      ]
    end
end

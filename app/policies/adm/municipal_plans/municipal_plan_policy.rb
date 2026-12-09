class Adm::MunicipalPlans::MunicipalPlanPolicy < ApplicationPolicy
  include Adm::MunicipalPlans::Concerns::MunicipalPlanManageable

  def self.officers_see_all?
    Setting["municipal_plans.officers_see_all"].present?
  end

  def index?
    administrator_or_officer?
  end

  def show?
    return true if municipal_plan_manager?
    return false unless @user&.municipal_plan_officer?
    return true if self.class.officers_see_all?

    assigned_officer?
  end

  def audits?
    show?
  end

  def add_memo?
    show?
  end

  def create?
    administrator_or_officer?
  end

  def new?
    create?
  end

  def update?
    return true if municipal_plan_manager?
    return false unless @user&.municipal_plan_officer?

    assigned_officer?
  end

  def edit?
    update?
  end

  def destroy?
    municipal_plan_manager?
  end

  # Handing a Vorhaben in is part of editing it; releasing it never is.
  def submit?
    update?
  end

  def archive?
    update?
  end

  def unarchive?
    update?
  end

  def archive_date?
    update? && @record.is_a?(MunicipalPlan) && @record.published?
  end

  def release?
    municipal_plan_manager?
  end

  def discard?
    return false unless @record.is_a?(MunicipalPlan) && @record.working_copy?
    return true if municipal_plan_manager?

    update? && !@record.submitted_for_release?
  end

  def convert?
    return false unless @user&.administrator?
    return false unless @record.is_a?(MunicipalPlan)

    @record.released_plan_id.nil? && @record.status == "published" && @record.working_copy.nil?
  end

  # Renumbering the list only makes sense for someone who sees all of it.
  def reorder?
    return true if municipal_plan_manager?
    return false unless @user&.municipal_plan_officer?

    self.class.officers_see_all?
  end

  class Scope < Scope
    def resolve
      return scope.all if user&.administrator? || user&.municipal_plan_manager?
      return scope.none unless user&.municipal_plan_officer?
      return scope.all if Adm::MunicipalPlans::MunicipalPlanPolicy.officers_see_all?

      scope.assigned_to_officer(user.municipal_plan_officer)
    end
  end

  private

    def administrator_or_officer?
      @user&.administrator? || @user&.municipal_plan_officer?
    end

    def assigned_officer?
      return false unless @record.is_a?(MunicipalPlan)

      officer = @user.municipal_plan_officer
      return true if @record.responsible == officer

      @record.responsible.is_a?(MunicipalPlan::OfficerGroup) &&
        @record.responsible.officers.exists?(id: officer.id)
    end
end

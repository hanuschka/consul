class Adm::MunicipalPlans::ProcedureStepPolicy < ApplicationPolicy
  include Adm::MunicipalPlans::Concerns::MunicipalPlanManageable

  def index?
    municipal_plan_manager?
  end

  def show?
    index?
  end

  def create?
    index?
  end

  def update?
    index?
  end

  def destroy?
    index?
  end

  class Scope < Scope
    def resolve
      return scope.all if user&.administrator? || user&.municipal_plan_manager?

      scope.none
    end
  end
end

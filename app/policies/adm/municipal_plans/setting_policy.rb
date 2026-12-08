class Adm::MunicipalPlans::SettingPolicy < ApplicationPolicy
  include Adm::MunicipalPlans::Concerns::MunicipalPlanManageable

  def show?
    municipal_plan_manager?
  end
end

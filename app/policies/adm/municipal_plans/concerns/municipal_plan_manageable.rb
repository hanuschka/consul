# Administrators and officers with management rights run the Vorhabenliste
# area: team, groups, categories, procedure steps, configuration and every
# Vorhaben. Switching the module on and off stays with administrators.
module Adm::MunicipalPlans::Concerns::MunicipalPlanManageable
  extend ActiveSupport::Concern

  private

    def municipal_plan_manager?
      @user&.administrator? || @user&.municipal_plan_manager? || false
    end
end

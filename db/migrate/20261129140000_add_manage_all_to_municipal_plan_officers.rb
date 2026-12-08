class AddManageAllToMunicipalPlanOfficers < ActiveRecord::Migration[7.2]
  def change
    add_column :municipal_plan_officers, :manage_all, :boolean, default: false, null: false
  end
end

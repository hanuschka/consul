class AddCreditsToAdminImages < ActiveRecord::Migration[7.2]
  def change
    add_column :admin_images, :credits, :string, default: ""
  end
end

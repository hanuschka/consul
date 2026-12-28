class AddLandingNavigationOverHeaderToSiteCustomizationPages < ActiveRecord::Migration[7.2]
  def change
    add_column :site_customization_pages, :landing_navigation_over_header, :string,
               default: "veil", null: false
  end
end

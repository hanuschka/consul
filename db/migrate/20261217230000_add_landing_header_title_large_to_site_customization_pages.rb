class AddLandingHeaderTitleLargeToSiteCustomizationPages < ActiveRecord::Migration[7.2]
  def change
    add_column :site_customization_pages, :landing_header_title_large, :boolean, default: false, null: false
  end
end

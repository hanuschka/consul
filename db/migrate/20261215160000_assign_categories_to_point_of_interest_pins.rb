class AssignCategoriesToPointOfInterestPins < ActiveRecord::Migration[7.2]
  # Pins set by citizens were saved without their category: the form only put the
  # picked category's name, colour and icon into the map feature. The name is
  # matched against the categories of the pin's phase; a name that is gone or
  # belongs to more than one category is left alone.
  def up
    assign_categories
  end

  def down
  end

  def assign_categories
    ProjektPointOfInterestPin.where(projekt_point_of_interest_category_id: nil).find_each do |pin|
      category = category_for(pin)
      next if category.nil?

      pin.update_column(:projekt_point_of_interest_category_id, category.id)
    end
  end

  private

    def category_for(pin)
      name = category_name_of(pin)
      return if name.blank?

      phase_categories = ProjektPointOfInterestCategory.where(projekt_phase_id: pin.projekt_phase_id)
      categories = phase_categories.where(name: name).to_a
      categories.first if categories.one?
    end

    def category_name_of(pin)
      location = MapLocation.where(mappable_type: "ProjektPointOfInterestPin", mappable_id: pin.id)
      features = location.pick(:features)
      return if features.blank?

      list = features["type"] == "FeatureCollection" ? features["features"] : [features]
      Array(list).filter_map { |feature| feature.dig("properties", "feature_category_name").presence }.first
    end
end

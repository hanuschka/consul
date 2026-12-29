class BackfillCategoriesOfPointOfInterestPins < ActiveRecord::Migration[7.2]
  # The previous citizen form kept the chosen category only on the marker of the map,
  # never on the place itself, so the category filter did not count these places.
  # A place gets the category its marker names when that name matches exactly one
  # category of its phase. Places with a category of their own stay as they are.
  def up
    execute <<~SQL
      WITH markers AS (
        SELECT pins.id AS pin_id, pins.projekt_phase_id,
               NULLIF(BTRIM(feature -> 'properties' ->> 'feature_category_name'), '') AS name
        FROM projekt_point_of_interest_pins pins
        JOIN map_locations ON map_locations.mappable_type = 'ProjektPointOfInterestPin'
                          AND map_locations.mappable_id = pins.id
        CROSS JOIN LATERAL jsonb_array_elements(
          CASE
          WHEN map_locations.features ->> 'type' = 'Feature' THEN jsonb_build_array(map_locations.features)
          WHEN jsonb_typeof(map_locations.features -> 'features') = 'array' THEN map_locations.features -> 'features'
          ELSE '[]'::jsonb
          END
        ) AS feature
        WHERE pins.projekt_point_of_interest_category_id IS NULL
      ),
      marker_names AS (
        SELECT pin_id, projekt_phase_id, MIN(name) AS name
        FROM markers
        GROUP BY pin_id, projekt_phase_id
        HAVING COUNT(name) > 0 AND COUNT(DISTINCT name) = 1
      ),
      matches AS (
        SELECT marker_names.pin_id, MIN(categories.id) AS category_id
        FROM marker_names
        JOIN projekt_point_of_interest_categories categories
          ON categories.projekt_phase_id = marker_names.projekt_phase_id
         AND categories.name = marker_names.name
        GROUP BY marker_names.pin_id
        HAVING COUNT(*) = 1
      )
      UPDATE projekt_point_of_interest_pins
      SET projekt_point_of_interest_category_id = matches.category_id
      FROM matches
      WHERE projekt_point_of_interest_pins.id = matches.pin_id
        AND projekt_point_of_interest_pins.projekt_point_of_interest_category_id IS NULL
    SQL
  end

  def down
  end
end

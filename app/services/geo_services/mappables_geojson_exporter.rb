module GeoServices
  class MappablesGeojsonExporter < ApplicationService
    def initialize(mappables)
      @mappables = mappables
    end

    def call
      JSON.generate(
        "type" => "FeatureCollection",
        "features" => collect_features
      )
    end

    private

      def collect_features
        @mappables.includes(:map_location).flat_map do |mappable|
          features = mappable.map_location&.features_json_data&.dig("features") || []
          next features unless mappable.respond_to?(:geojson_export_properties)

          extra_properties = mappable.geojson_export_properties
          features.each { |feature| (feature["properties"] ||= {}).merge!(extra_properties) }
        end
      end
  end
end

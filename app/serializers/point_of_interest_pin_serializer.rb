class PointOfInterestPinSerializer < BaseSerializer
  attr_reader :pin

  def initialize(pin, client: nil)
    @pin = pin
    @client = client
  end

  def serialize
    pin_data = pin.as_json(
      only: [
        :id,
        :projekt_point_of_interest_category_id,
        :title,
        :description,
        :address,
        :created_by_staff,
        :projekt_phase_id,
        :created_at,
        :updated_at
      ]
    )

    rating_counts = pin.rating_counts
    pin_data.merge!(
      rating_up: rating_counts[:up],
      rating_down: rating_counts[:down],
      translations: serialize_translations(pin),
      map_location: serialize_map_location(pin.map_location),
      **serialize_external_reference(pin)
    )

    if pin.image.present?
      serialized_image = ImageSerializer.new(pin.image, include_variants: true).serialize
      pin_data[:image] = serialized_image if serialized_image.present?
    end

    if admin_client?
      pin_data[:author_id] = pin.author_id
    end

    if pin.author.present?
      pin_data[:author] = serialize_author(pin.author)
    end

    if pin.respond_to?(:projekt_point_of_interest_category) && pin.projekt_point_of_interest_category.present?
      pin_data[:category] = {
        id: pin.projekt_point_of_interest_category.id,
        name: pin.projekt_point_of_interest_category.name,
        color: pin.projekt_point_of_interest_category.color,
        icon: pin.projekt_point_of_interest_category.icon
      }
    end

    if pin.projekt_phase.present?
      pin_data[:projekt_phase] = {
        id: pin.projekt_phase.id,
        title: pin.projekt_phase.phase_tab_name,
        type: pin.projekt_phase.type,
        projekt_id: pin.projekt_phase.projekt_id
      }

      if pin.projekt_phase.projekt.present?
        projekt = pin.projekt_phase.projekt
        pin_data[:projekt] = {
          id: projekt.id,
          title: projekt.page&.title || projekt.name
        }
      end
    end

    pin_data
  end

  def self.serialize_collection(pins, client: nil)
    pins.map { |pin| new(pin, client: client).serialize }
  end
end


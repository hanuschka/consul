class Geocoding::Address < ApplicationRecord
  self.table_name = "geocoding_addresses"

  validates :oid, presence: true, uniqueness: true
  validates :street, :house_number, presence: true
  validates :latitude, presence: true,
                       numericality: { greater_than_or_equal_to: -90, less_than_or_equal_to: 90 }
  validates :longitude, presence: true,
                        numericality: { greater_than_or_equal_to: -180, less_than_or_equal_to: 180 }

  before_validation :assign_search_text

  def self.normalize(text)
    text.to_s.downcase.gsub(/[^[:alnum:]]+/, " ").squish
  end

  def self.search_text_for(street:, house_number:, postcode:, place:)
    normalize([street, house_number, postcode, place].compact_blank.join(" "))
  end

  def label
    "#{street} #{house_number}, #{[postcode, place].compact_blank.join(" ")}"
  end

  def coordinates
    [latitude.to_f, longitude.to_f]
  end

  def address
    label
  end

  def data
    geocoder_data
  end

  def geocoder_data
    {
      "lat" => latitude.to_s,
      "lon" => longitude.to_s,
      "display_name" => label,
      "address" => {
        "road" => street,
        "house_number" => house_number,
        "postcode" => postcode,
        "city" => place
      }.compact_blank
    }
  end

  private

    def assign_search_text
      self.search_text = self.class.search_text_for(street:, house_number:, postcode:, place:)
    end
end

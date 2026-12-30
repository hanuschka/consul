module Geocoding::AddressLookup
  DEFAULT_LIMIT = 8
  NEAREST_WITHIN_METERS = 50
  METERS_PER_DEGREE = 111_320.0

  module_function

  def available?
    Geocoding::Address.exists?
  end

  def search(query, limit: DEFAULT_LIMIT)
    tokens = Geocoding::Address.normalize(query).split
    return [] if tokens.empty?

    scope = tokens.reduce(Geocoding::Address.all) { |relation, token| relation.merge(token_condition(token)) }
    house_numbers = tokens.select { |token| house_number_token?(token) }

    scope = scope.order(Arel.sql(exact_house_number_order(house_numbers))) if house_numbers.any?

    scope
      .order(Arel.sql(Geocoding::Address.sanitize_sql_array(
        ["similarity(search_text, ?) DESC", tokens.join(" ")]
      )))
      .order(:street, Arel.sql("length(house_number)"), :house_number)
      .limit(limit)
      .to_a
  end

  def nearest(latitude, longitude, within: NEAREST_WITHIN_METERS)
    latitude = latitude.to_f
    longitude = longitude.to_f
    delta_latitude = within / METERS_PER_DEGREE
    delta_longitude = within / (METERS_PER_DEGREE * Math.cos(latitude * Math::PI / 180))

    Geocoding::Address
      .where(latitude: (latitude - delta_latitude)..(latitude + delta_latitude),
             longitude: (longitude - delta_longitude)..(longitude + delta_longitude))
      .map { |address| [address, distance(latitude, longitude, *address.coordinates)] }
      .select { |_address, meters| meters <= within }
      .min_by { |_address, meters| meters }
      &.first
  end

  def distance(latitude, longitude, other_latitude, other_longitude)
    north = (other_latitude - latitude) * METERS_PER_DEGREE
    east = (other_longitude - longitude) * METERS_PER_DEGREE * Math.cos(latitude * Math::PI / 180)

    Math.sqrt(north**2 + east**2)
  end

  def token_condition(token)
    if postcode_token?(token)
      Geocoding::Address.where(postcode: token)
    elsif house_number_token?(token)
      prefix = "#{Geocoding::Address.sanitize_sql_like(token)}%"
      Geocoding::Address.where("lower(house_number) LIKE ?", prefix)
    else
      Geocoding::Address.where("search_text LIKE ?", "%#{Geocoding::Address.sanitize_sql_like(token)}%")
    end
  end

  def postcode_token?(token)
    token.match?(/\A\d{5}\z/)
  end

  def house_number_token?(token)
    token.match?(/\A\d/) && !postcode_token?(token)
  end

  def exact_house_number_order(house_numbers)
    Geocoding::Address.sanitize_sql_array(
      ["CASE WHEN lower(house_number) IN (?) THEN 0 ELSE 1 END", house_numbers]
    )
  end
end

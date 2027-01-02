class OfferSerializer < BaseSerializer
  attr_reader :offer

  def self.serialize_collection(resources, **settings)
    super(resources, category_groups: category_groups, **settings)
  end

  def self.category_groups
    Offer::CategoryGroup.active.includes(:translations).to_a
  end

  def initialize(offer, category_groups: self.class.category_groups)
    @offer = offer
    @category_groups = category_groups
  end

  def serialize
    {
      id: offer.id,
      title: offer.title,
      short_description: offer.short_description,
      times: offer.times,
      costs: offer.costs,
      registration: offer.registration,
      location_type: offer.location_type,
      address: offer.address,
      contact_name: offer.contact_name,
      contact_phone: offer.contact_phone,
      contact_email: offer.contact_email,
      contact_website: offer.contact_website,
      expires_on: offer.expires_on,
      updated_at: offer.updated_at,
      provider: serialize_provider,
      categories: serialize_categories,
      category_groups: serialize_category_groups,
      map_location: serialize_map_location,
      image: serialize_image
    }
  end

  private

    def serialize_provider
      return if offer.provider.blank?

      { id: offer.provider.id, name: offer.provider.name, logo_url: provider_logo_url }
    end

    def provider_logo_url
      ImageSerializer.new(offer.provider.logo, include_variants: false).serialize&.dig(:url)
    end

    def serialize_categories
      @category_groups.to_h { |group| [group.param_key, category_list(group)] }
    end

    def serialize_category_groups
      @category_groups.map do |group|
        { id: group.id, key: group.key, name: group.name, categories: category_list(group) }
      end
    end

    def category_list(group)
      offer.categories_of(group).map { |category| { id: category.id, name: category.name } }
    end

    def serialize_map_location
      pin = offer.map_location&.pin_coordinates
      return if pin.blank?

      { latitude: pin[:latitude], longitude: pin[:longitude] }
    end

    # While images are switched off for offers, the public pages show none, so the API returns none either.
    def serialize_image
      return if offer.image.blank? || Setting["offers.images"].blank?

      ImageSerializer.new(offer.image, include_variants: false).serialize
    end
end

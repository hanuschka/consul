# frozen_string_literal: true

# The plain list view of the offers overview. Next to the title and the provider
# it has one column per category group that has at least one category, so a group
# an administrator fills or empties shows up or disappears without code changes.
class Offers::TableComponent < ApplicationComponent
  STATE_ICONS = { suspended: "eye-slash", deactivated: "power-off", expired: "calendar-times" }.freeze

  attr_reader :offers, :caption

  def initialize(offers:, categories_by_kind:, caption:)
    @offers = offers
    @categories_by_kind = categories_by_kind
    @caption = caption
  end

  def category_kinds
    @category_kinds ||= Offer::Category::KINDS.select { |kind| @categories_by_kind[kind].present? }
  end

  def caption_id
    @caption_id ||= "offers-table-caption-#{SecureRandom.hex(4)}"
  end

  def region_label
    t("custom.offers.index.table.region_label")
  end

  def title_label
    t("custom.offers.index.table.columns.title")
  end

  def provider_label
    Offer.human_attribute_name(:provider)
  end

  def location_label
    t("custom.offers.index.table.columns.location_type")
  end

  def kind_label(kind)
    t("activerecord.attributes.offer/category.kinds.#{kind}")
  end

  def category_names(offer, kind)
    offer.categories_of(kind).map(&:name).select(&:present?).join(", ")
  end

  def location_text(offer)
    t("custom.offers.location_types.#{offer.location_type}") if offer.location_type.present?
  end

  # Only editors and the offer's own provider see unpublished offers, so only they see these notes.
  def unpublished_states(offer)
    STATE_ICONS.select { |state, _| offer.public_send(:"#{state}?") }
  end

  def state_label(state)
    t("custom.offers.index.#{state}_label")
  end
end

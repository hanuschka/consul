# frozen_string_literal: true

# The table of the offers overview, in the look of every table
# (Resources::List::TableComponent). Next to the title and the provider it has one column per
# category group that has at least one category, so a group an administrator fills or empties
# shows up or disappears without code changes; the place closes the row. The title sorts
# both ways. On a phone the provider and the first group stand below the title.
class Offers::TableComponent < Resources::List::TableComponent
  STATE_ICONS = { suspended: "eye-slash", deactivated: "power-off", expired: "calendar-times" }.freeze
  TITLE_ORDERS = { ascending: "title", descending: "title_desc", first: :ascending }.freeze

  def initialize(offers:, categories_by_kind:, caption: nil, orders: nil, **options)
    orders ||= TITLE_ORDERS.values_at(:ascending, :descending)
    super(resources: offers, caption: caption, orders: orders, **options)
    @categories_by_kind = categories_by_kind
  end

  def columns
    @columns ||= [
      column(:title, t("custom.offers.index.table.columns.title"), order: TITLE_ORDERS),
      column(:provider, Offer.human_attribute_name(:provider), phone: :meta),
      *category_kinds.map do |kind|
        column(:"category_#{kind}", t("activerecord.attributes.offer/category.kinds.#{kind}"), phone: :meta)
      end,
      column(:location_type, t("custom.offers.index.table.columns.location_type"))
    ]
  end

  def default_caption
    t("custom.offers.index.table.caption")
  end

  def title(offer)
    offer.title
  end

  def url(offer)
    helpers.offer_path(offer)
  end

  def title_link_options(_offer)
    { data: { turbolinks: false } }
  end

  # Only editors and the offer's own provider see unpublished offers, so only they see these notes.
  def title_note(offer)
    states = STATE_ICONS.select { |state, _| offer.public_send(:"#{state}?") }
    return if states.empty?

    safe_join(states.map do |state, icon|
      tag.span(class: "resources-table--note offers-table--state") do
        safe_join([tag.i(class: "fas fa-#{icon}", aria: { hidden: true }),
                   t("custom.offers.index.#{state}_label")])
      end
    end)
  end

  def cell(offer, column)
    kind = column.key.to_s.delete_prefix("category_")
    return quiet(category_names(offer, kind)) if kind != column.key.to_s

    super
  end

  def cell_provider(offer)
    quiet(offer.provider&.name)
  end

  def cell_location_type(offer)
    quiet(t("custom.offers.location_types.#{offer.location_type}")) if offer.location_type.present?
  end

  private

    def category_kinds
      @category_kinds ||= Offer::Category::KINDS.select { |kind| @categories_by_kind[kind].present? }
    end

    def category_names(offer, kind)
      offer.categories_of(kind).map(&:name).select(&:present?).join(", ")
    end
end

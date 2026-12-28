class SiteCustomization::ContentCard < ApplicationRecord
  KINDS = %w[
    active_projekts
    current_projekts
    latest_user_activity
    current_polls
    latest_resources
    expired_projekts
    events
  ].freeze

  DEFAULT_SETTINGS = {
    "active_projekts" => { "limit" => 3 },
    "current_projekts" => { "limit" => 3 },
    "latest_user_activity" => {},
    "current_polls" => { "limit" => 3 },
    "latest_resources" => {
      "debates_limit" => 3,
      "proposals_limit" => 3,
      "investments_limit" => 3,
      "deficiency_reports_limit" => 0
    },
    "expired_projekts" => { "limit" => 3 },
    "events" => { "limit" => 3 }
  }.freeze

  # Kinds whose entries an admin can put in order by hand. The order is kept in the settings
  # next to the limits, as a list of record ids.
  ITEM_ORDER_KINDS = %w[active_projekts current_projekts current_polls expired_projekts events].freeze
  ITEM_ORDER_KEY = "item_order".freeze

  store :settings, coder: YamlInJsonbCoder.new(:settings)
  store_accessor :settings, *DEFAULT_SETTINGS.map { |_k, v| v.keys }.flatten.uniq

  belongs_to :landing_page, class_name: "SiteCustomization::Page", optional: true

  translates :title, touch: true
  include Globalizable
  include MachineTranslatable

  scope :active, -> { where(active: true).includes(:translations) }
  scope :homepage, -> { where(landing_page_id: nil) }
  scope :for_landing_page, -> (landing_page_id) { where(landing_page_id: landing_page_id) }

  default_scope { order(:given_order) }

  def self.get_or_create_for_homepage
    get_or_create
  end

  def self.get_or_create_for_landing_page(landing_page_id)
    get_or_create(landing_page_id: landing_page_id)
  end

  def self.get_or_create(landing_page_id: nil)
    kinds = KINDS

    if landing_page_id.present?
      kinds = kinds.excluding("latest_user_activity")
    end

    kinds.map do |kind|
      find_or_create_by_params = {
        kind: kind,
        landing_page_id: (landing_page_id.presence || nil)
      }

      find_or_create_by!(find_or_create_by_params) do |card|
        card.title = default_titles[kind]
        card.settings = DEFAULT_SETTINGS[kind]
        card.given_order = KINDS.index(kind) + 1
      end
    end.sort_by(&:given_order)
  end

  def self.order_content_cards(ordered_array)
    ordered_array.each_with_index do |card_id, order|
      find(card_id).update_column(:given_order, (order + 1))
    end
  end

  def item_order_supported?
    ITEM_ORDER_KINDS.include?(kind)
  end

  # Ids of the entries in the order an admin chose; empty while the tile sorts on its own.
  def item_order
    Array((settings || {})[ITEM_ORDER_KEY]).map(&:to_i)
  end

  def item_order=(ids)
    ids = Array(ids).map(&:to_i).select(&:positive?).uniq
    other_settings = (settings || {}).to_h.except(ITEM_ORDER_KEY)

    self.settings = ids.empty? ? other_settings : other_settings.merge(ITEM_ORDER_KEY => ids)
  end

  # The records in the chosen order. Everything the order does not name yet (an entry that
  # joined later, such as a new project) comes first, in the order it came in, so the newest
  # entries stay in front.
  def in_item_order(records)
    records = records.to_a
    positions = item_order.each_with_index.to_h
    return records if positions.empty?

    unordered, ordered = records.partition { |record| positions.exclude?(record.id) }

    unordered + ordered.sort_by { |record| positions[record.id] }
  end

  def self.default_titles
    {
      "active_projekts" => "Laufende Projekte",
      "current_projekts" => "Laufende Projekte mit aktiver Beteiligung",
      "latest_user_activity" => "Meine Aktivitäten",
      "current_polls" => "Laufende Abstimmungen",
      "latest_resources" => "Neueste Beiträge",
      "expired_projekts" => "Abgeschlossene Projekte",
      "events" => "Veranstaltungen"
    }
  end
end

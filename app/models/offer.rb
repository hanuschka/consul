class Offer < ApplicationRecord
  include Mappable
  include Imageable
  include SectionTrackable

  translates :title, touch: true
  translates :short_description, touch: true
  translates :times, touch: true
  translates :costs, touch: true
  translates :registration, touch: true
  include Globalizable
  include MachineTranslatable
  include Searchable

  belongs_to :author, class_name: "User", optional: true
  belongs_to :provider, class_name: "Offer::Provider", optional: true, inverse_of: :offers

  has_many :category_assignments, class_name: "Offer::CategoryAssignment", dependent: :destroy,
    inverse_of: :offer
  has_many :categories, through: :category_assignments, source: :category

  enum :review_status, { checked: 0, added: 1, changed: 2 }, prefix: :review

  # Where the offer takes place. An online offer has no address and no place on
  # the map, so both are dropped when it is saved.
  LOCATION_TYPES = %w[on_site online hybrid].freeze
  enum :location_type, LOCATION_TYPES.index_by(&:itself), prefix: :location, validate: true
  before_validation :forget_place, if: :location_online?

  # The texts are kept in the translations, which are saved after the offer
  # itself. Changes are therefore logged once everything has been saved.
  after_save :log_section_activity_saved, unless: :saved_change_to_id?

  scope :not_suspended, -> { where(suspended_at: nil) }
  scope :suspended, -> { where.not(suspended_at: nil) }
  scope :deactivated, -> { where.not(deactivated_at: nil) }
  scope :expired, -> { where("offers.expires_on < ?", Date.current) }
  scope :published, -> {
    not_suspended.where(deactivated_at: nil).where("offers.expires_on IS NULL OR offers.expires_on >= ?", Date.current)
  }

  scope :sort_by_title, ->(direction = :asc) {
    locale = connection.quote(I18n.locale.to_s)
    direction = direction.to_s.casecmp?("desc") ? "DESC" : "ASC"

    reorder(Arel.sql(<<~SQL.squish))
      (SELECT t.title FROM offer_translations t
        WHERE t.offer_id = offers.id
        ORDER BY (t.locale = #{locale}) DESC, t.id ASC
        LIMIT 1) #{direction} NULLS LAST, offers.id #{direction}
    SQL
  }

  attr_accessor :provider_required

  validates :provider_id, presence: true, if: :provider_required
  validates_translation :title, presence: true
  validate :short_description_present
  validates :contact_email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :contact_website, format: { with: %r{\Ahttps?://[^\s]+\z}i }, allow_blank: true
  validate :required_categories_present

  def self.search(terms)
    pg_search(terms)
  end

  def self.listed_for(user)
    return published if user.blank?
    return all if user.administrator? || user.offer_manager?

    published.or(where(provider_id: Offer::Provider.for_user(user).select(:id)))
  end

  # The offers an account answers for: those of its providers and those it created itself.
  def self.own_for(user)
    return none if user.blank?

    where(provider_id: Offer::Provider.for_user(user).select(:id)).or(where(author_id: user.id))
  end

  def suspended?
    suspended_at.present?
  end

  def deactivated?
    deactivated_at.present?
  end

  def expired?
    expires_on.present? && expires_on < Date.current
  end

  def published?
    !suspended? && !deactivated? && !expired?
  end

  def deactivate!
    update_column(:deactivated_at, Time.current)
  end

  def activate!
    update_column(:deactivated_at, nil)
  end

  def mark_for_review
    self.review_status = new_record? || review_added? ? :added : :changed
  end

  def mark_checked!
    update_column(:review_status, :checked)
  end

  def suspend!
    update_column(:suspended_at, Time.current)
  end

  def unsuspend!
    update_column(:suspended_at, nil)
  end

  def categories_of(group_or_key)
    if group_or_key.is_a?(Offer::CategoryGroup)
      categories.select { |category| category.offer_category_group_id == group_or_key.id }
    else
      group_id = Offer::CategoryGroup.where(key: group_or_key.to_s).pick(:id)
      categories.select { |category| category.offer_category_group_id == group_id }
    end
  end

  def section_tracking_section
    "offers"
  end

  def searchable_values
    {
      provider&.name => "B",
      address => "C"
    }.merge!(searchable_category_values).merge!(searchable_globalized_values)
  end

  def searchable_translations_definitions
    {
      title => "A",
      short_description => "B",
      times => "D",
      costs => "D",
      registration => "D"
    }
  end

  def section_tracking_user
    author
  end

  def searchable_category_values
    Offer::Category.joins(:category_assignments)
                   .where(offer_category_assignments: { offer_id: id })
                   .includes(:translations)
                   .each_with_object({}) do |category, values|
      category_search_locales(category).each do |locale|
        Globalize.with_locale(locale) do
          values[category.name] = "A"
          values[category.keywords] = "A"
        end
      end
    end
  end

  private

    def log_section_activity_updated
    end

    def log_section_activity_saved
      changed = saved_changes.keys - ["updated_at"]

      if association(:translations).loaded?
        changed |= translations.flat_map { |translation| translation.saved_changes.keys } -
                   %w[id offer_id locale created_at updated_at]
      end

      log_section_activity("updated", metadata: { "changed_fields" => changed }) if changed.any?
    end

    def category_search_locales(category)
      return category.translations.map(&:locale) unless MachineTranslation.enabled?

      [MachineTranslation.authored_locale(category)].compact
    end

    def forget_place
      self.address = nil
      return if map_location.blank?

      map_location.features = { "type" => "FeatureCollection", "features" => [] }
    end

    def short_description_present
      return if Nokogiri::HTML5.fragment(short_description.to_s).text.tr(" ", " ").strip.present?

      errors.add(:short_description, :blank)
    end

    def required_categories_present
      selected_categories = category_assignments.reject(&:marked_for_destruction?).filter_map(&:category)
      selected_group_ids = selected_categories.map(&:offer_category_group_id)

      missing = Offer::CategoryGroup.required.active.where.not(id: selected_group_ids).includes(:translations)
      missing.to_a.each do |group|
        errors.add(:base, I18n.t("activerecord.errors.models.offer.category_required", category: group.name))
      end
    end
end

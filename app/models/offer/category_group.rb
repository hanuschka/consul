class Offer::CategoryGroup < ApplicationRecord
  PREDEFINED_KEYS = %w[offer_type social_area].freeze
  DEFAULT_ICON = "tag".freeze

  translates :name, touch: true
  include Globalizable
  include MachineTranslatable

  has_many :categories, class_name: "Offer::Category", foreign_key: :offer_category_group_id,
    dependent: :destroy, inverse_of: :group

  validates_translation :name, presence: true
  validates :key, uniqueness: true, allow_nil: true
  validate :name_fits_csv_export

  default_scope { order(given_order: :asc, id: :asc) }

  scope :active, -> { where(id: Offer::Category.unscoped.select(:offer_category_group_id)) }
  scope :required, -> { where(required: true) }
  scope :filled, -> { active.includes(:translations, categories: :translations) }

  before_destroy :ensure_not_in_use, prepend: true

  def self.order_groups(ordered_ids)
    ordered_ids.each_with_index do |id, order|
      find(id).update_column(:given_order, order + 1)
    end
  end

  def predefined?
    key.in?(PREDEFINED_KEYS)
  end

  def param_key
    key.presence || "group_#{id}"
  end

  def in_use?
    Offer::CategoryAssignment.joins(:category)
                             .where(offer_categories: { offer_category_group_id: id })
                             .exists?
  end

  def icon_name
    icon.presence || DEFAULT_ICON
  end

  private

    def name_fits_csv_export
      header = csv_header(self)
      return if header.blank?

      if Offers::CsvExport.reserved_headers.any? { |reserved| reserved.strip.casecmp?(header) }
        errors.add(:name, :reserved_for_csv)
      elsif Offer::CategoryGroup.where.not(id: id).includes(:translations).any? { |other| csv_header(other) == header }
        errors.add(:name, :taken)
      end
    end

    def csv_header(group)
      Offers::CsvImport.group_header(group).strip.downcase
    end

    def ensure_not_in_use
      return unless in_use?

      errors.add(:base, I18n.t("activerecord.errors.models.offer/category_group.in_use"))
      throw :abort
    end
end

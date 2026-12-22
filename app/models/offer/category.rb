class Offer::Category < ApplicationRecord
  translates :name, touch: true
  translates :keywords, touch: true
  include Globalizable
  include MachineTranslatable

  belongs_to :group, class_name: "Offer::CategoryGroup", foreign_key: :offer_category_group_id,
    inverse_of: :categories

  has_many :category_assignments, class_name: "Offer::CategoryAssignment",
    foreign_key: :offer_category_id, dependent: :destroy, inverse_of: :category
  has_many :offers, through: :category_assignments

  validates_translation :name, presence: true

  default_scope { order(given_order: :asc, id: :asc) }

  before_destroy :ensure_not_in_use, prepend: true
  after_commit :reindex_offers_search, on: :update

  def safe_to_destroy?
    !offers.exists?
  end

  def self.order_categories(ordered_ids)
    ordered_ids.each_with_index do |id, order|
      find(id).update_column(:given_order, order + 1)
    end
  end

  private

    def reindex_offers_search
      offers.includes(:translations, :provider).find_each(&:calculate_tsvector)
    end

    def ensure_not_in_use
      return if safe_to_destroy?

      errors.add(:base, I18n.t("activerecord.errors.messages.restrict_dependent_destroy.has_many",
                               record: Offer.model_name.human(count: 2)))
      throw :abort
    end
end

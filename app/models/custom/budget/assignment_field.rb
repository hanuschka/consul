# A field of its own for sorting the investments of a budget internally, such as the responsible
# department. Staff see it in the administration and its exports, citizens never do.
class Budget::AssignmentField < ApplicationRecord
  MAX_PER_BUDGET = 6
  NAME_MAX_LENGTH = 100

  belongs_to :budget
  has_many :values, -> { order(:id) }, class_name: "Budget::AssignmentValue", inverse_of: :field,
                                       dependent: :destroy
  has_many :assignments, class_name: "Budget::FieldAssignment", inverse_of: :field,
                         dependent: :delete_all

  accepts_nested_attributes_for :values, allow_destroy: true, reject_if: ->(attributes) do
    attributes["id"].blank? && attributes["name"].blank?
  end

  normalizes :name, with: ->(name) { name.squish }

  validates :name, presence: true, length: { maximum: NAME_MAX_LENGTH },
                   uniqueness: { scope: :budget_id, case_sensitive: false }
  validate :value_names_distinct
  validate :within_limit, on: :create

  def self.available_for?(budget)
    where(budget: budget).count < MAX_PER_BUDGET
  end

  private

    # Compared within the form, not against the table: two values may swap their names in one go.
    def value_names_distinct
      remaining = values.reject { |value| value.marked_for_destruction? || value.name.blank? }

      remaining.group_by { |value| value.name.downcase }.each_value do |same_name|
        same_name.drop(1).each do |value|
          value.errors.add(:name, :taken)
          errors.add(:values, :taken)
        end
      end
    end

    def within_limit
      return if budget.blank? || self.class.available_for?(budget)

      errors.add(:base, :too_many_fields, count: MAX_PER_BUDGET)
    end
end

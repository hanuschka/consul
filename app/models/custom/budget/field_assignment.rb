# The value an investment has in one assignment field.
class Budget::FieldAssignment < ApplicationRecord
  belongs_to :investment, -> { with_hidden }, class_name: "Budget::Investment",
                                              inverse_of: :field_assignments
  belongs_to :field, class_name: "Budget::AssignmentField", inverse_of: :assignments
  belongs_to :value, class_name: "Budget::AssignmentValue", inverse_of: :assignments

  validates :field_id, uniqueness: { scope: :investment_id }
  validate :value_belongs_to_field
  validate :field_belongs_to_budget

  private

    def value_belongs_to_field
      errors.add(:value, :invalid) if value && value.field_id != field_id
    end

    def field_belongs_to_budget
      errors.add(:field, :invalid) if field && investment && field.budget_id != investment.budget_id
    end
end

class Budget::AssignmentValue < ApplicationRecord
  belongs_to :field, class_name: "Budget::AssignmentField", inverse_of: :values
  has_many :assignments, class_name: "Budget::FieldAssignment", foreign_key: :value_id,
                         inverse_of: :value, dependent: :delete_all

  normalizes :name, with: ->(name) { name.squish }

  validates :name, presence: true, length: { maximum: Budget::AssignmentField::NAME_MAX_LENGTH }
end

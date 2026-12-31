class Sentiment < ApplicationRecord
  translates :name, touch: true
  include Globalizable
  include MachineTranslatable

  belongs_to :projekt_phase
  has_many :proposals, -> { with_hidden }, dependent: :nullify, inverse_of: :sentiment
  has_many :debates, -> { with_hidden }, dependent: :nullify, inverse_of: :sentiment
  has_many :budget_investments, -> { with_hidden }, class_name: "Budget::Investment",
                                                    dependent: :nullify, inverse_of: :sentiment

  default_scope { order(:id) }
end

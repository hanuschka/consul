class Poll::Question::Row < ApplicationRecord
  translates :title, touch: true
  include Globalizable
  include MachineTranslatable

  belongs_to :question, class_name: "Poll::Question", inverse_of: :rows
  has_many :answers, class_name: "Poll::Answer", inverse_of: :row, dependent: :nullify
  has_many :partial_results, class_name: "Poll::PartialResult", inverse_of: :row, dependent: :nullify

  validates_translation :title, presence: true
  validates :given_order, presence: true, uniqueness: { scope: :question_id }
end

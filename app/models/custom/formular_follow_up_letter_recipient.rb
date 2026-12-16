class FormularFollowUpLetterRecipient < ApplicationRecord
  belongs_to :formular_follow_up_letter
  belongs_to :formular_answer

  delegate :formular, to: :formular_follow_up_letter

  scope :deliverable, -> { where.not(email: [nil, ""]) }

  before_create :set_token

  def self.generate_subscription_token
    SecureRandom.base58(32)
  end

  private

    def set_token
      self.subscription_token = self.class.generate_subscription_token
    end
end

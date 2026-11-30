class UnregisteredNewsletterSubscriber < ApplicationRecord
  CONFIRMATION_PERIOD = 14.days

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :email, presence: true, format: { with: Devise.email_regexp }
  validates :email, uniqueness: true

  has_secure_token :confirmation_token
  has_secure_token :unsubscribe_token

  scope :confirmed, -> {
    where(confirmed: true)
  }
  scope :expired, -> { where(confirmed: [false, nil]).where(created_at: ...CONFIRMATION_PERIOD.ago) }
  scope :not_expired, -> { where(confirmed: true).or(where(created_at: CONFIRMATION_PERIOD.ago..)) }

  def not_confirmed?
    !confirmed?
  end
end

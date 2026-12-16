class Administrator < ApplicationRecord
  belongs_to :user, -> { with_hidden }, touch: true
  has_many :budget_administrators, dependent: :destroy

  delegate :name, :email, :name_and_email, to: :user

  validates :user_id, presence: true, uniqueness: true

  scope :with_user, -> { includes(:user) }

  # A former admin stops getting the Mitmachbox's alert mails and weekly report.
  after_destroy_commit :opt_out_of_mitmachbox_mails

  def description_or_name
    description.presence || name
  end

  def description_or_name_and_email
    "#{description_or_name} (#{email})"
  end

  private

    def opt_out_of_mitmachbox_mails
      Mitmachbox::NotificationOptOutJob.perform_later(user_id) if Mitmachbox.configured?
    end
end

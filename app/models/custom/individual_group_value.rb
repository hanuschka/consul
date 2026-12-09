class IndividualGroupValue < ApplicationRecord
  translates :name, touch: true
  include Globalizable
  include MachineTranslatable

  belongs_to :individual_group
  has_many :user_individual_group_values, dependent: :destroy
  has_many :users, through: :user_individual_group_values
  has_and_belongs_to_many :projekts
  has_and_belongs_to_many :projekt_phases

  validates :name, presence: true

  scope :hard, -> { joins(:individual_group).where(individual_groups: { kind: "hard" }) }
  scope :soft, -> { joins(:individual_group).where(individual_groups: { kind: "soft" }) }

  around_save :update_user_assignments

  def self.normalize_email(email)
    return if email.blank?

    email.strip.downcase.gsub(/[[:space:]\u200B\uFEFF]/, "")
  end

  def self.valid_email_address(value)
    email = normalize_email(value).to_s

    email.match?(URI::MailTo::EMAIL_REGEXP) ? email : nil
  end

  def add_from_csv(file_path)
    emails = IndividualGroupValues::CsvEmails.call(file_path).emails
    return 0 if emails.empty?

    registered_emails_by_user_id = User.where(email: emails).pluck(:id, :email).to_h
    registered_emails = registered_emails_by_user_id.values
    pending_emails = emails - registered_emails

    transaction do
      if registered_emails_by_user_id.any?
        UserIndividualGroupValue.insert_all(
          registered_emails_by_user_id.keys.map { { user_id: it, individual_group_value_id: id } }
        )
      end

      self.auto_join_emails = (auto_join_emails.compact_blank - registered_emails) | pending_emails
      save!
    end

    emails.size
  end

  def add_email(email)
    return false unless apply_email(email)

    auto_join_emails.reject!(&:blank?)
    save!
    true
  end

  def add_user(user)
    return false if user.blank?

    users << user unless users.include?(user)
    remove_auto_join_email(user.email)
    true
  end

  def stored_email?(email)
    email = self.class.normalize_email(email)
    return false if email.blank?

    auto_join_emails.include?(email) || users.exists?(["LOWER(users.email) = ?", email])
  end

  def remove_auto_join_email(email)
    email = self.class.normalize_email(email)
    return if email.blank?
    return unless auto_join_emails.include?(email)

    auto_join_emails.delete(email)
    save!
  end

  private

    def apply_email(email)
      email = self.class.valid_email_address(email)
      return false if email.blank?

      user = User.find_by(email: email)

      if user.present?
        users << user unless users.include?(user)
        auto_join_emails.delete(email) if auto_join_emails.include?(email)
      else
        auto_join_emails << email unless auto_join_emails.include?(email)
      end

      true
    end

    def update_user_assignments
      if email_pattern_changed? && email_pattern.start_with?("@")
        users_to_add = User.where("email LIKE ?", "%#{email_pattern}").where.not(id: users.ids)
        users << users_to_add
      end

      yield
    end
end

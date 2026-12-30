load Rails.root.join("app", "models", "user.rb")

User.class_eval do
  audited only: [:email, :username, :first_name, :last_name, :registered_address_id,
                 :city_name, :plz, :street_name, :street_number, :street_number_extension,
                 :unique_stamp, :verified_at, :company_name]

  include Imageable
  has_one_attached :background_image

  BACKGROUND_IMAGE_CONTENT_TYPES = %w[image/jpeg image/png image/gif image/webp].freeze

  SORTING_OPTIONS = { id: "id", name: "username", email: "email", city_name: "city_name",
    created_at: "created_at", verified_at: "verified_at" }.freeze

  def User.client_erased_personal_data
    %i[
      house_number location bam_street_id bam_unique_stamp
      bam_letter_verification_code bam_letter_verification_code_sent_at
    ]
  end

  User::RECIPIENT_GREETING_OPTIONS = %w[username first_name full_name formal].freeze
  User::ERASED_PERSONAL_DATA = %i[
    first_name last_name date_of_birth gender street_name street_number street_number_extension
    plz city_name registered_address_id city_street_id geozone_id
    document_type document_last_digits current_sign_in_ip last_sign_in_ip guest_user_agent oauth_email
    company_name official_position auth_image_link temporary_auth_token
    temporary_auth_token_valid_until letter_verification_code redeemable_code
    sms_confirmation_code verified_at
  ].index_with(nil).freeze
  devise :database_authenticatable, :registerable, :confirmable, :recoverable, :rememberable,
         :timeoutable,
         :validatable, :omniauthable, :password_expirable, :secure_validatable,
         authentication_keys: [:login]

  def self.timeout_in
    minutes = Setting["extended_option.gdpr.devise_timeout_min"].to_i
    minutes = 30 if minutes < 1
    minutes.minutes
  end

  delegate :registered_address_street, to: :registered_address, allow_nil: true
  delegate :registered_address_city, to: :registered_address, allow_nil: true
  delegate :district, to: :registered_address, allow_nil: true

  attr_accessor :form_registered_address_city_id,
                :form_registered_address_street_id,
                :form_registered_address_id

  # Accounts opened by staff on behalf of a citizen only ever carry an email address, so the
  # profile fields the public registration form collects cannot be validated on that save.
  attr_accessor :created_on_behalf_of

  before_validation :strip_whitespace

  before_create :set_default_privacy_settings_to_false, if: :gdpr_conformity?
  after_create :attempt_verification_after_registration, if: -> { Setting["feature.melderegister"].present? }
  after_create :take_votes_from_erased_user
  around_update :reset_verification_status #cli
  after_create -> { update_column(:geozone_id, geozone_with_plz&.id) }
  after_create :assign_individual_group_values_based_on_email_pattern
  after_create :assign_individual_group_values_based_on_auto_join_emails
  after_create :assign_offer_providers_based_on_auto_join_emails
  after_create :fulfill_pending_role_assignments
  after_save :move_unregistered_newsletter_subscription, if: :saved_change_to_confirmed_email?

  has_many :projekts, -> { with_hidden }, foreign_key: :author_id, inverse_of: :author
  has_many :projekt_imports, dependent: :destroy
  has_many :projekt_questions, foreign_key: :author_id #, inverse_of: :author
  has_many :memos
  has_many :deficiency_reports, -> { with_hidden }, foreign_key: :author_id, inverse_of: :author
  has_many :user_individual_group_values, dependent: :destroy
  has_many :individual_group_values, through: :user_individual_group_values
  has_many :offer_provider_users, class_name: "Offer::ProviderUser", dependent: :destroy
  has_one :deficiency_report_officer, class_name: "DeficiencyReport::Officer"
  has_one :municipal_plan_officer, class_name: "MunicipalPlan::Officer"
  has_one :projekt_manager
  has_one :landing_page_manager
  has_one :deficiency_report_manager
  has_many :ideas, inverse_of: :author, foreign_key: :author_id
  has_one :idea_officer, class_name: "Idea::Officer"
  has_one :idea_manager
  has_one :officing_manager
  has_one :offer_manager, dependent: :destroy
  belongs_to :registered_address, optional: true

  scope :outside_bam, -> {
    joins("LEFT JOIN registered_addresses ON users.registered_address_id = registered_addresses.id
           LEFT JOIN registered_address_cities ON registered_addresses.registered_address_city_id = registered_address_cities.id")
      .where("(registered_address_cities.name IS NULL OR registered_address_cities.name != 'Bamberg' OR users.location = 'not_citizen')")
      .where.not(bam_letter_verification_code: nil)
      .order(id: :desc)
  }

  has_many :projekt_subscriptions, -> { where(active: true) }
  has_many :projekt_phase_subscriptions
  has_one :whatsapp_account, class_name: "Whatsapp::Account"

  belongs_to :api_client, optional: true

  scope :projekt_managers,           -> { joins(:projekt_manager) }
  scope :valuators,                  -> { joins(:valuator) }
  scope :idea_managers,              -> { joins(:idea_manager) }
  scope :officing_managers,          -> { joins(:officing_manager) }
  scope :deficiency_report_managers, -> { joins(:deficiency_report_manager) }
  scope :verified, -> { where.not(verified_at: nil) }
  scope :to_reverify, -> { active.verified.where("verified_at < ?", 6.months.ago).where(reverify: true) }
  scope :not_guests, -> { where(guest: false) }
  scope :actual, -> { active.not_guests.where.not(email: nil).where.not(confirmed_at: nil) }

  validate :email_should_not_be_used_by_hidden_user
  validate :password_complexity, if: :password_required?

  validates :first_name, presence: true, on: :create, if: :extended_registration?
  validates :last_name, presence: true, on: :create, if: :extended_registration?
  validates :gender, presence: true, on: :create, if: :extended_registration?
  validates :date_of_birth, presence: true, on: :create, if: :extended_registration?

  validates :registered_address_id, presence: true, on: :create, if: :validate_registered_address?

  validates :city_name, presence: true, on: :create, if: :validate_regular_address_fields?
  validates :plz, presence: true, on: :create, if: :validate_regular_address_fields?
  validates :street_name, presence: true, on: :create, if: :validate_regular_address_fields?
  validates :street_number, presence: true, on: :create, if: :validate_regular_address_fields?

  validates :document_type, presence: true, on: :create, if: :document_required?
  validates :document_last_digits, presence: true, on: :create, if: :document_required?

  validates :terms_data_storage, acceptance: { allow_nil: false }, on: :create, unless: :guest?
  validates :terms_data_protection, acceptance: { allow_nil: false }, on: :create
  validates :terms_general, acceptance: { allow_nil: false }, on: :create

  validate :only_one_system_user, if: :system_user?
  validate :background_image_content_type, if: -> { attachment_changes["background_image"].present? }

  class << self
    def order_filter(params)
      sorting_key = params[:sort_by]&.downcase&.to_sym
      allowed_sort_option = SORTING_OPTIONS[sorting_key]
      direction = params[:direction] == "desc" ? "desc" : "asc"

      if allowed_sort_option.present?
        order("#{allowed_sort_option} #{direction}")
      elsif sorting_key == :roles
        if direction == "asc"
          all.sort_by { |user| role = user.roles.first.to_s; [role.empty? ? 1 : 0, role] }
        else
          all.sort_by { |user| role = user.roles.first.to_s; [role.empty? ? 0 : 1, role] }.reverse
        end
      else
        order(id: :desc)
      end
    end

    def newsletter_subscriber_ids
      User.actual.where(newsletter: true).ids
    end

    alias all_newsletter_subscriber_ids newsletter_subscriber_ids

    def administrators_ids
      joins(:administrator).ids
    end

    def system
      @system_user ||= Users::SystemUserService.call
    end

    def find_or_create_by_phone!(phone)
      User.with_hidden.find_by(confirmed_phone: phone) || create_phone_account!(phone)
    end

    def create_phone_account!(phone)
      User.create!(
        username: generate_phone_username,
        email: nil,
        confirmed_phone: phone,
        confirmed_at: Time.current,
        locale: I18n.locale.to_s,
        terms_general: true,
        terms_data_protection: true,
        terms_data_storage: true,
        skip_password_validation: true,
        email_digest: false,
        email_on_direct_message: false,
        email_on_proposal_notification: false
      )
    end

    def generate_phone_username
      prefix = I18n.t("sms_sign_in.username_prefix")

      loop do
        username = "#{prefix}-#{SecureRandom.random_number(1_000_000).to_s.rjust(6, "0")}"
        break username unless User.with_hidden.exists?(username: username)
      end
    end
  end

  def actual?
    self.class.actual.include?(self)
  end

  def not_actual?
    !actual?
  end

  def only_one_system_user
    return if User.where(system_user: true).where.not(id: id).none?

    errors.add(:system_user, :taken)
  end

  def background_image_content_type
    return unless background_image.attached?
    return if BACKGROUND_IMAGE_CONTENT_TYPES.include?(background_image.content_type)

    errors.add(:background_image, :invalid_content_type)
  end

  def validate_registered_address?
    return false unless extended_registration?
    return false unless RegisteredAddress.present?

    acceptable_values = ["0", nil]

    [form_registered_address_city_id,
      form_registered_address_street_id,
      form_registered_address_id].none? { |v| acceptable_values.include?(v) }
  end

  def validate_regular_address_fields?
    return false unless extended_registration?
    return true if RegisteredAddress.none?

    form_registered_address_city_id == "0" ||
      form_registered_address_street_id == "0" ||
      form_registered_address_id == "0"
  end

  def verify!
    return false unless stamp_unique?

    take_votes_from_erased_user
    update!(
      verified_at: Time.current,
      geozone_id: geozone_with_plz&.id,
      unique_stamp: prepare_unique_stamp
    )

    update_conditional_ballots_for_relevant_budgets
    update_conditional_votes
    true
  end

  def unverify!
    update!(
      verified_at: nil,
      geozone_id: nil,
      unique_stamp: nil
    )
  end

  def take_votes_from_erased_user
    return if erased?
    return if unique_stamp.blank?

    erased_user = User.erased.find_by(unique_stamp: User.erased_identifier(unique_stamp))

    if erased_user.present?
      take_votes_from(erased_user)
      erased_user.update!(unique_stamp: nil, document_number: nil, document_type: nil) # modified for cli
    end
  end

  def stamp_unique?
    User.where.not(id: id).find_by(unique_stamp: prepare_unique_stamp).blank?
  end

  def self.erased_identifier(value)
    return if value.blank?

    secret = Rails.application.secret_key_base
    OpenSSL::HMAC.hexdigest("SHA256", secret, "erased user identifier:#{value}").upcase
  end

  def self.erased_document_identifier(document_number, document_type)
    return if document_number.blank?

    erased_identifier("#{document_type}:#{document_number}")
  end

  def erased_identity_digests
    {
      unique_stamp: User.erased_identifier(unique_stamp.presence || prepare_unique_stamp),
      document_number: User.erased_document_identifier(document_number, document_type)
    }
  end

  def prepare_unique_stamp
    return nil if first_name.blank? || last_name.blank? || date_of_birth.blank? || plz.blank?

    first_name.downcase + "_" +
      last_name.downcase + "_" +
      date_of_birth.to_date.strftime("%Y_%m_%d") + "_" +
      plz.to_s
  end

  def gdpr_conformity?
    Setting["extended_feature.gdpr.gdpr_conformity"].present?
  end

  def set_default_privacy_settings_to_false
    self.public_activity = false
    self.public_interests = false
    self.email_on_comment = false
    self.email_on_comment_reply = false
    self.newsletter = false
    self.email_digest = false
    self.email_on_direct_message = false
  end

  def deficiency_report_votes(deficiency_reports)
    voted = votes.for_deficiency_reports(Array(deficiency_reports).map(&:id))
    voted.each_with_object({}) { |v, h| h[v.votable_id] = v.value }
  end

  def deficiency_report_officer?
    deficiency_report_officer.present?
  end

  def municipal_plan_officer?
    municipal_plan_officer.present?
  end

  # An officer with management rights runs the Vorhabenliste area like an administrator.
  def municipal_plan_manager?
    municipal_plan_officer&.manage_all? || false
  end

  def idea_officer?
    idea_officer.present?
  end

  def hard_individual_group_value_ids
    @hard_individual_group_value_ids ||= individual_group_values.hard.ids
  end

  def projekt_manager?(projekt = nil)
    if projekt.present?
      projekt_manager.present? &&
        (projekt_manager.manage_all_projekts? ||
          projekt.projekt_managers.include?(projekt_manager))
    else
      projekt_manager.present?
    end
  end

  def has_pm_permission_to?(permission, projekt)
    return true if administrator?
    return false unless projekt_manager?

    projekt_manager.allowed_to?(permission, projekt)
  end

  def landing_page_manager?(page = nil)
    if page.present?
      landing_page_manager.present? && landing_page_manager.allowed_to?(page)
    else
      landing_page_manager.present?
    end
  end

  def officing_manager?
    officing_manager.present?
  end

  def phone_account?
    email.blank? && confirmed_phone.present?
  end

  def extended_registration?
    return false if created_on_behalf_of || phone_account?

    !organization? && !erased? && !guest? && Setting["extra_fields.registration.extended"].present?
  end

  def document_required?
    return false if created_on_behalf_of || phone_account?

    !organization? && !erased? && !guest? && Setting["extra_fields.registration.check_documents"].present?
  end

  def citizen?
    (RegisteredAddress::District.any? && district.present?) ||
      (Geozone.any? && geozone.present?)
  end

  def verified?
    !unverified?
  end

  def data_complete?
    first_name.present? && last_name.present? && date_of_birth.present? &&
      city_name.present? && plz.present? && street_name.present? && street_number.present?
  end

  def formatted_address
    return registered_address.formatted_name if registered_address.present?

    "#{street_name} #{street_number}#{street_number_extension}"
  end

  def reverify!
    return if organization?

    initially_verified = verified?
    verification_attempt_successful = transaction do
      unverify!
      attempt_verification
    end

    if initially_verified && !verification_attempt_successful
      NotificationServices::UserReverificationFailedNotifier.call(id)
    elsif !initially_verified && verification_attempt_successful
      NotificationServices::UserReverificationSucceededNotifier.call(id)
    end
  end

  def roles
    roles = []
    roles << :admin if administrator?
    roles << :moderator if moderator?
    roles << :valuator if valuator?
    roles << :manager if manager?
    roles << :poll_officer if poll_officer?
    roles << :official if official?
    roles << :organization if organization?
    roles
  end

  # def full_name
  #   if first_name.present? && last_name.present?
  #     "#{first_name} #{last_name}"
  #   else
  #     name
  #   end
  # end

  def public_name
    return nil if !public_activity? || guest?

    name
  end

  def first_letter_of_name
    (first_name || name)&.chars&.first&.upcase
  end

  def unread_notifications_count
    notifications.where(read_at: nil).count
  end

  def deficiency_report_manager?
    deficiency_report_manager.present?
  end

  # cli_methods

  def full_name
    "#{first_name} #{last_name}"
  end

  def citizen?
    location == "citizen" || registered_address_city&.name == "Bamberg"
  end

  def username
    full_name
  end

  def username_required?
    false
  end

  def reset_verification_status
    if (first_name_changed? || last_name_changed? || date_of_birth_changed? || plz_changed?) &&
        verified_at.present? &&
        unique_stamp.present?
      update_columns(verified_at: nil, unique_stamp: nil)
    end

    yield
  end
  # cli_methods

  def idea_manager?
    idea_manager.present?
  end

  def bypasses_direct_message_reception?
    administrator? || deficiency_report_manager? || deficiency_report_officer?
  end

  def may_send_direct_messages?
    email_on_direct_message? || bypasses_direct_message_reception?
  end

  def accepts_direct_messages_from?(sender)
    email_on_direct_message? || sender.bypasses_direct_message_reception?
  end

  def offer_manager?
    offer_manager.present?
  end

  def recipient_greeting
    case Setting["email_templates.recipient_greeting"]
    when "first_name" then informal_recipient_greeting(first_name)
    when "full_name" then informal_recipient_greeting(complete_name)
    when "formal" then formal_recipient_greeting
    else informal_recipient_greeting(username)
    end
  end

  def send_welcome_email
    return if User.where(id: id, welcome_email_sent_at: nil).update_all(welcome_email_sent_at: Time.current).zero?

    Mailer.welcome(self).deliver_later
  end

  private

    def informal_recipient_greeting(name)
      I18n.t("mailer.recipient_greeting.informal", name: name.presence || username)
    end

    def formal_recipient_greeting
      if last_name.present? && %w[male female].include?(gender)
        I18n.t("mailer.recipient_greeting.formal_#{gender}", last_name: last_name)
      else
        I18n.t("mailer.recipient_greeting.neutral", name: complete_name || username)
      end
    end

    def complete_name
      "#{first_name} #{last_name}" if first_name.present? && last_name.present?
    end

    def geozone_with_plz
      Geozone.find_with_plz(plz)
    end

    def strip_whitespace
      self.first_name = first_name.strip unless first_name.nil?
      self.last_name = last_name.strip unless last_name.nil?
      self.city_name = city_name.strip unless city_name.nil?
      self.street_name = street_name.strip unless street_name.nil?
      self.street_number = street_number.strip unless street_number.nil?
      self.street_number_extension = street_number_extension.strip unless street_number_extension.nil?
    end

    def email_should_not_be_used_by_hidden_user
      return if email.blank?

      if User.only_hidden.where.not(id: id).find_by(email: email).present?
        errors.add(:email, "Diese E-Mail-Adresse wurde bereits verwendet. Ggf. wurde das Konto geblockt. Bitte kontaktieren Sie uns per E-Mail.")
      end
    end

    def password_complexity
      return unless password.present?

      # at least three of the following four elements: a capital letter, a small letter, a digit, or a special symbol
      special_symbols = "~!@#$%^&*()_-+={}[]|:;,<>.?/"
      escaped_special_symbols = Regexp.escape(special_symbols)

      regex_pattern = /^(?=.*[A-Z])(?=.*[a-z])(?=.*\d)|(?=.*[A-Z])(?=.*[a-z])(?=.*[#{escaped_special_symbols}])|(?=.*[A-Z])(?=.*\d)(?=.*[#{escaped_special_symbols}])|(?=.*[a-z])(?=.*\d)(?=.*[#{escaped_special_symbols}])/

      unless password.match?(regex_pattern)
        errors.add :password, :low_complexity
      end
    end

    def attempt_verification
      return false if organization?
      return false if erased?
      return false unless data_complete?
      return false unless residency_valid?

      verify!
    end

    def attempt_verification_after_registration
      attempt_verification
    rescue RemoteCensusApi::Unavailable
      false
    end

    def census_data
      RemoteCensusApi.new.call(first_name: first_name,
                               last_name: last_name,
                               street_name: registered_address&.registered_address_street&.name.presence || street_name,
                               street_number: registered_address&.street_number.presence || street_number,
                               street_number_extension: registered_address&.street_number_extension.presence || street_number_extension,
                               plz: registered_address&.registered_address_street&.plz.presence || plz,
                               city_name: registered_address&.registered_address_city&.name.presence || city_name,
                               date_of_birth: date_of_birth&.strftime("%Y-%m-%d"),
                               gender: gender)
    end

    def residency_valid?
      return true if organization?

      census_data.valid?
    end

    def remove_audits
      audits.destroy_all
    end

    def remove_personal_records
      FailedCensusCall.where(user_id: id).delete_all
      Poll::Voter.where(user_id: id).update_all(document_number: nil, gender: nil)
      Signature.where(user_id: id).update_all(document_number: nil, date_of_birth: nil, postal_code: nil)
      ProjektEventRegistration.where(user_id: id).update_all(first_name: nil, last_name: nil, email: nil)
      SectionContactPerson.where(user_id: id).destroy_all
      GraphqlUser.where(user_id: id).delete_all
      Audit.where(user_type: "User", user_id: id).update_all(remote_address: nil)
      remove_formular_answer_contact_data
      return unless User.connection.table_exists?(:visits)

      User.connection.delete(User.sanitize_sql(["DELETE FROM visits WHERE user_id = ?", id]))
    end

    def remove_formular_answer_contact_data
      formular_answers = FormularAnswer.where(submitter_id: id)
      FormularFollowUpLetterRecipient.where(formular_answer_id: formular_answers.select(:id)).delete_all

      formular_answers.includes(formular: :formular_fields).find_each do |answer|
        email_keys = answer.formular_fields.select { |field| field.kind == "email" }.map(&:key)
        answer.update_columns(original_submitter_email: nil, answers: answer.answers.except(*email_keys))
      end
    end

    def remove_subscriptions
      ProjektSubscription.where(user_id: id).delete_all
      ProjektPhaseSubscription.where(user_id: id).delete_all
      whatsapp_account&.destroy!
    end

    def update_conditional_ballots_for_relevant_budgets
      Budget::Ballot.where(user_id: id).joins(:budget).select { |b| b.budget.balloting? }.each do |ballot|
        permission_problem_present = ballot.budget.projekt_phase.permission_problem(self).present?
        next if permission_problem_present

        ballot.update!(conditional: false)
      end
    end

    def update_conditional_votes
      Vote.where(voter: self, conditional: true)
          .includes(:votable)
          .group_by(&:votable)
          .each do |votable, votes|
        next if votable.blank?
        next unless votable.respond_to?(:conditional_vote_confirmable_for?)
        next unless votable.conditional_vote_confirmable_for?(self)

        Vote.where(id: votes.map(&:id)).update_all(conditional: false)
        votable.update_cached_votes
      end
    end

    def assign_individual_group_values_based_on_email_pattern
      return unless email.present?

      IndividualGroupValue.where.not(email_pattern: "").find_each do |group_value|
        next if group_value.users.include?(self)
        next unless group_value.email_pattern.start_with?("@")
        next unless email.ends_with?(group_value.email_pattern)

        group_value.users << self
      end
    end

    def assign_individual_group_values_based_on_auto_join_emails
      return unless email.present?

      IndividualGroupValue.where("? = ANY(auto_join_emails)", email).find_each do |group_value|
        group_value.users << self unless group_value.users.include?(self)
        group_value.remove_auto_join_email(email)
      end
    end

    def assign_offer_providers_based_on_auto_join_emails
      return unless email.present?

      Offer::Provider.where("? = ANY(auto_join_emails)", email.downcase).find_each do |provider|
        provider.link_user(self)
      end
    end

    def fulfill_pending_role_assignments
      return unless email.present?

      PendingRoleAssignment.for_email(email).find_each do |pending|
        pending.fulfill!(self)
      end
    end

    def saved_change_to_confirmed_email?
      confirmed? && email.present? && !guest? &&
        (saved_change_to_confirmed_at? || saved_change_to_email?)
    end

    def move_unregistered_newsletter_subscription
      UnregisteredNewsletterSubscribers::MoveToAccount.call(self)
    end
end

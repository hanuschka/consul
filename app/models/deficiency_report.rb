class DeficiencyReport < ApplicationRecord
  include Taggable
  include Mappable
  include Imageable
  include Documentable
  include Searchable
  include OnBehalfOfSubmittable
  include Notifiable
  include Milestoneable
  include Memoable
  include SectionTrackable
  translates :title, touch: true
  translates :description, touch: true
  translates :summary, touch: true
  translates :official_answer, touch: true
  translates :reporter_answer, touch: true
  include Globalizable
  include MachineTranslatable

  acts_as_votable
  acts_as_paranoid column: :hidden_at
  include ActsAsParanoidAliases

  audited only: %i[video_url on_behalf_of recorded_by_id cached_votes_up cached_votes_down
                   deficiency_report_status_id deficiency_report_category_id
                   deficiency_report_subcategory_id responsible_type responsible_id
                   admin_accepted]
  has_associated_audits
  translation_class.class_eval do
    audited associated_with: :globalized_model,
            only: DeficiencyReport.translated_attribute_names

    def destroy
      run_callbacks :destroy
      true
    end
  end

  attr_accessor :officer_id, :officer_group_id

  belongs_to :category, class_name: "DeficiencyReport::Category", foreign_key: :deficiency_report_category_id
  belongs_to :status, class_name: "DeficiencyReport::Status", foreign_key: :deficiency_report_status_id
  belongs_to :subcategory, class_name: "DeficiencyReport::Subcategory",
    foreign_key: :deficiency_report_subcategory_id
  belongs_to :intake_channel, class_name: "DeficiencyReport::IntakeChannel",
    foreign_key: :deficiency_report_intake_channel_id
  belongs_to :author, -> { with_hidden }, class_name: "User", inverse_of: :deficiency_reports
  belongs_to :recorded_by, -> { with_hidden }, class_name: "User", optional: true, inverse_of: false
  belongs_to :responsible, polymorphic: true
  has_many :comments, as: :commentable, inverse_of: :commentable, dependent: :destroy
  has_many :watches, class_name: "DeficiencyReport::Watch", dependent: :destroy,
    inverse_of: :deficiency_report
  has_many :watchers, through: :watches, source: :user
  has_one :feedback_form, class_name: "DeficiencyReport::FeedbackForm", dependent: :destroy
  has_many_attached :official_answer_documents

  delegate :approximated_address, to: :map_location, allow_nil: true

  validate :official_answer_documents_acceptable

  validates :deficiency_report_category_id, presence: true
  validates :author, presence: true
  validates :map_location, presence: true, on: :create, if: :map_location_required?
  validates :deficiency_report_intake_channel_id, presence: true, on: :create, if: :intake_channel_required?

  before_validation :assign_default_intake_channel, on: :create
  before_validation :clear_mismatched_subcategory

  # validates :terms_of_service, acceptance: { allow_nil: false }, on: :create #custom
  validates :resource_terms, acceptance: { allow_nil: false }, on: :create #custom

  validates_translation :title, presence: true

  before_save :calculate_hot_score

  scope :assigned, -> { where.not(responsible_type: nil).where.not(responsible_id: nil) }
  scope :not_assigned, -> { where(responsible_type: nil).or(where(responsible_id: nil)) }

  # A subquery rather than a join, so this stays structurally compatible with assigned_to_officer
  # and the two can be combined with .or in the overview filter.
  scope :watched_by, ->(user) {
    return none if user.blank?

    where(id: DeficiencyReport::Watch.where(user_id: user.id).select(:deficiency_report_id))
  }

  # The Anliegen an officer is responsible for, either in person or through one of their groups.
  scope :assigned_to_officer, ->(officer) {
    return none if officer.blank?

    where(
      "(responsible_type = ? AND responsible_id = ?) OR (responsible_type = ? AND responsible_id IN (?))",
      "DeficiencyReport::Officer", officer.id,
      "DeficiencyReport::OfficerGroup", officer.officer_groups.select(:id)
    )
  }

  scope :sort_by_most_commented,       -> { reorder(comments_count: :desc) }
  scope :sort_by_hot_score,            -> { reorder(hot_score: :desc) }
  scope :sort_by_newest,               -> { reorder(created_at: :desc) }
  scope :by_author, ->(user_id) {
    return if user_id.nil?

    where(author_id: user_id)
  }
  scope :admin_accepted, -> { Setting["deficiency_reports.admin_acceptance_required"].present? ? where(admin_accepted: true) : all }

  scope :closed, -> { joins(:status).where(deficiency_report_statuses: { archive_reports: true }) }
  scope :not_closed, -> { joins(:status).where(deficiency_report_statuses: { archive_reports: false }) }
  scope :archived, -> { where.not(archived_at: nil) }
  scope :not_archived, -> { where(archived_at: nil) }
  scope :closed_to_archive, -> { closed.not_archived.where(status_changed_at: ...7.days.ago) }

  # Whichever of the two timestamps sits closer to now is the one the reminder delay counts from.
  OVERDUE_EFFECTIVE_DATE_SQL = <<~SQL.squish.freeze
    (
      CASE
        WHEN abs(EXTRACT(EPOCH FROM (deficiency_reports.assigned_at - CURRENT_TIMESTAMP))) <
             abs(EXTRACT(EPOCH FROM (deficiency_reports.status_changed_at - CURRENT_TIMESTAMP))) THEN deficiency_reports.assigned_at
        ELSE deficiency_reports.status_changed_at
      END
    )::date
  SQL

  OVERDUE_THRESHOLD_SQL = "CURRENT_DATE - (deficiency_report_statuses.reminder_delay || ' days')::interval".freeze

  scope :overdue_candidates, -> {
    assigned.not_closed
      .where.not(status_changed_at: nil)
      .where.not(deficiency_report_statuses: { reminder_delay: [nil, 0] })
      .where(official_answer: [nil, ""], reporter_answer: [nil, ""])
  }
  scope :overdue, -> { overdue_candidates.where(Arel.sql("#{OVERDUE_EFFECTIVE_DATE_SQL} <= #{OVERDUE_THRESHOLD_SQL}")) }

  pg_search_scope :address_search,
    associated_against: {
      map_location: :approximated_address
    },
    using: {
      trigram: {
        threshold: 0.08
      }
    },
    ignoring: :accents

  def audited_changes(**options)
    ch_attrs = {}

    if super.has_key?("deficiency_report_status_id")
      old_status_title = DeficiencyReport::Status.find_by(id: deficiency_report_status_id_was)&.title
      ch_attrs["deficiency_report_status_id"] = [old_status_title, status&.title]
    end

    if super.has_key?("deficiency_report_category_id")
      old_category_name = DeficiencyReport::Category.find_by(id: deficiency_report_category_id_was)&.name
      ch_attrs["deficiency_report_category_id"] = [old_category_name, category&.name]
    end

    if super.has_key?("deficiency_report_subcategory_id")
      old_subcategory_name = DeficiencyReport::Subcategory.find_by(id: deficiency_report_subcategory_id_was)&.name
      ch_attrs["deficiency_report_subcategory_id"] = [old_subcategory_name, subcategory&.name]
    end

    if super.has_key?("responsible_type") || super.has_key?("responsible_id")
      if responsible_type_was.present?
        old_responsible_name = responsible_type_was.constantize.find_by(id: responsible_id_was)&.name
      else
        old_responsible_name = ""
      end
      ch_attrs["responsible"] = [old_responsible_name, responsible&.name]
    end

    super.except(
      "responsible_type", "responsible_id"
    ).merge!(ch_attrs)
  end

  def self.search(terms)
    pg_search(terms)
  end

  def self.archive_closed
    closed_to_archive.update_all(archived_at: Time.zone.now)
  end

  def self.submissions_open?
    Setting["deficiency_reports.show_create_report_button"].present?
  end

  def searchable_values
    {
      id.to_s               => "A",
      author&.username      => "B",
      on_behalf_of => "B",
      tag_list.join(" ")    => "B"
    }.merge!(searchable_globalized_values)
  end

  def searchable_translations_definitions
    { title       => "A",
      description => "D",
      official_answer => "D" }
  end

  def to_param
    "#{id}-#{title}".parameterize
  end

  def code
    "CONSUL-DF-#{created_at.strftime("%Y-%m")}-#{id}"
  end

  def on_behalf_of_differs_from_author?
    on_behalf_of.present? && on_behalf_of != author.username
  end

  def on_behalf_of_account_linked?
    recorded_by.present? && recorded_by_id != author_id
  end

  def self.machine_translation_excluded_attributes
    [:reporter_answer]
  end

  def self.separate_reporter_answer?
    Setting["deficiency_reports.separate_reporter_answer"].present?
  end

  def answered?
    official_answer.present? || reporter_answer.present?
  end

  def public_answer_same_as_reporter?
    official_answer.presence == reporter_answer.presence
  end

  def official_answer_for_reporter
    self.class.separate_reporter_answer? ? reporter_answer : official_answer
  end

  def reporter_mailable?
    return false if author&.email.blank?

    recorded_by_id.nil? || recorded_by_id != author_id
  end

  def publicly_visible?
    return false if hidden?

    Setting["deficiency_reports.admin_acceptance_required"].blank? || admin_accepted?
  end

  def total_votes
    cached_votes_total
  end

  def likes
    cached_votes_up
  end

  def dislikes
    cached_votes_down
  end

  def votes_score
    cached_votes_score
  end

  def votable_by?(user)
    user.present?
  end

  def self.deficiency_report_orders
    orders = %w[hot_score newest most_commented]
    orders.delete("hot_score") unless Setting["deficiency_reports.allow_voting"]
    orders
  end

  def register_vote(user, vote_value)
    if votable_by?(user)
      vote_by(voter: user, vote: vote_value)
    end
  end

  def calculate_hot_score
    self.hot_score = ScoreCalculator.hot_score(self)
  end

  def comments_allowed?(user)
    true
  end

  # Block form rather than exists?, so a preloaded :watches association answers this in memory
  # instead of one query per row in the overview.
  def watched_by?(user)
    return false if user.blank?

    watches.any? { |watch| watch.user_id == user.id }
  end

  def responsible_officers(responsible = self.responsible)
    case responsible
    when DeficiencyReport::Officer
      [responsible]
    when DeficiencyReport::OfficerGroup
      responsible.officers
    else
      []
    end
  end

  def email_officers_individually?(responsible = self.responsible)
    return true unless responsible.is_a?(DeficiencyReport::OfficerGroup)

    responsible.default_email.blank? ||
      Setting["deficiency_reports.officer_groups_only_for_assignment"].blank?
  end

  def archived?
    self.class.archived.exists?(id: id)
  end

  def section_tracking_section
    "deficiency_reports"
  end

  def section_tracking_user
    author
  end

  def assign_responsible_on_filing(filed_by)
    officer = filed_by&.deficiency_report_officer
    return assign_default_responsible if officer.blank? || officer.manage_all?

    update_columns(
      responsible_type: officer.class.name,
      responsible_id: officer.id,
      assigned_at: Time.zone.now
    )
  end

  def assign_default_responsible
    default_responsible = district&.default_deficiency_report_responsible ||
                          subcategory&.default_responsible ||
                          category&.default_responsible

    if default_responsible.present?
      update_columns(
        responsible_type: default_responsible.class.name,
        responsible_id: default_responsible.id,
        assigned_at: Time.zone.now
      )
    end
  end

  # Switched off, the setting keeps its row with an empty value; a setting that was never stored
  # means required. Setting[] reads both as nil, so the stored value is asked for directly.
  def map_location_required?
    value = Setting.where(key: "deficiency_reports.map_location_required").pick(:value)
    value.nil? || value.present?
  end

  # Staff filing for somebody else have to say how the report reached them; a citizen filing for
  # themselves never sees the field and is stamped with the default channel instead.
  #
  # The channel check keeps this in step with the forms, which only render the select once channels
  # exist: without it, turning the setting on before configuring any channel would block every
  # on-behalf-of submission with a field nobody can fill.
  def intake_channel_required?
    Setting["deficiency_reports.intake_channel_required_for_on_behalf_of"].present? &&
      on_behalf_of.present? &&
      DeficiencyReport::IntakeChannel.exists?
  end

  private

    def official_answer_documents_acceptable
      return unless attachment_changes.key?("official_answer_documents")

      blobs = official_answer_documents.map(&:blob)
      allowed = Document.accepted_content_types
      limit = self.class.max_documents_allowed

      if allowed.present? && blobs.any? { |blob| allowed.exclude?(blob.content_type) }
        errors.add(:base, I18n.t("deficiency_reports.official_answer_documents.wrong_type",
                                 types: Document.humanized_accepted_content_types))
      end

      if blobs.any? { |blob| blob.byte_size > Document.max_file_size.megabytes }
        errors.add(:base, I18n.t("deficiency_reports.official_answer_documents.too_large",
                                 size: Document.max_file_size))
      end

      if limit.positive? && blobs.size > limit
        errors.add(:base, I18n.t("deficiency_reports.official_answer_documents.too_many", count: limit))
      end
    end

    def assign_default_intake_channel
      return if deficiency_report_intake_channel_id.present? || intake_channel_required?

      self.intake_channel = DeficiencyReport::IntakeChannel.default
    end

    # A subcategory only means anything under its own category, so moving a report to a different
    # category drops one that no longer belongs. Silent rather than an error on purpose: the
    # cascading form and the inline editor never produce the pair, so the only way to arrive here
    # is a stale form, where refusing the save would strand the user on a field they cannot see.
    def clear_mismatched_subcategory
      return if deficiency_report_subcategory_id.blank?
      return if subcategory&.deficiency_report_category_id == deficiency_report_category_id

      self.deficiency_report_subcategory_id = nil
    end
end

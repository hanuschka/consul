load Rails.root.join("app", "models", "proposal.rb")
class Proposal < ApplicationRecord
include MachineTranslatable
  include Labelable
  include Sentimentable
  include ResourceBelongsToProjekt
  include OnBehalfOfSubmittable
  include Memoable
  include ConditionallyVotable
  include SimilarContributionsCheckable
  include MarkedAreasValidation
  include CoverVideoable
  include EvaluationSourceable
  include SavableAsDraft

  VOTES_FOR_SUCCESS_KEY = "option.resource.votes_for_proposal_success".freeze

  belongs_to :old_projekt, class_name: "Projekt", foreign_key: :projekt_id # TODO: remove column after data migration con1538

  delegate :projekt, to: :projekt_phase, allow_nil: true
  belongs_to :projekt_phase
  belongs_to :masterportal_pin, optional: true
  has_many :geozone_restrictions, through: :projekt_phase
  has_many :geozone_affiliations, through: :projekt_phase
  has_many :registered_address_district_affiliations, through: :projekt_phase

  delegate :votable_by?, to: :projekt_phase
  delegate :comments_allowed?, to: :projekt_phase

  validates_translation :description, presence: true, unless: -> { validation_context == :draft }
  validates :projekt_phase, presence: true
  validate :description_sanitized
  validates :external_source, presence: true, if: :external_id?
  validates :external_id, uniqueness: { scope: [:projekt_phase_id, :external_source] }, allow_nil: true

  # Catalog B12's "moderation decision" trigger. Both directions count: a
  # proposal being accepted and a proposal being hidden are each a decision the
  # author asked to hear about, and hearing only about the good one would make
  # the setting a lie.
  after_update_commit :notify_whatsapp_moderation_decision

  # validates :terms_of_service, acceptance: { allow_nil: false }, on: :create
  validates :resource_terms, acceptance: { allow_nil: false }, on: :create #custom

  after_update_commit :notify_author_about_official_answer

  scope :admin_accepted, -> { where(admin_accepted: true) }
  scope :masterportal_linked, -> { where.not(masterportal_pin_id: nil) }
  scope :user_created, -> { where(masterportal_pin_id: nil) }
  scope :with_index_card_associations, -> {
    preload(
      :translations,
      :image,
      { map_location: { card_image_attachment: :blob }},
      { cover_video: { attachment_attachment: :blob } },
      :sentiment,
      :tags,
      :community,
      :votes_for,
      :projekt_labels,
      author: [:organization, :image],
      projekt_phase: [
        :settings,
        :projekt_labels,
        :geozone_restrictions,
        { projekt: [:translations, { page: :translations }] }
      ]
    )
  }
  scope :with_min_supports, ->(min_supports) {
    if min_supports.to_i > 0
      where("proposals.cached_votes_up >= ?", min_supports.to_i)
    else
      all
    end
  }
  scope :meets_minimum_supports, -> {
    restricted = ProjektPhaseSetting
      .where(key: "option.resource.minimum_supports_to_show")
      .where.not(value: ["0", "", nil])
      .pluck(:projekt_phase_id, :value)

    if restricted.empty?
      all
    else
      restricted_phase_ids = restricted.map(&:first)
      conditions = restricted.map do |phase_id, val|
        sanitize_sql_array(
          ["(proposals.projekt_phase_id = ? AND proposals.cached_votes_up >= ?)", phase_id, val.to_i]
        )
      end

      where(
        sanitize_sql_array(["proposals.projekt_phase_id NOT IN (?)", restricted_phase_ids]) +
        " OR " + conditions.join(" OR ")
      )
    end
  }
  scope :base_selection, -> {
    published
      .not_archived
      .not_retired
      .admin_accepted
  }

  scope :with_current_projekt, -> { joins(projekt_phase: :projekt).merge(Projekt.current) }
  scope :by_author, ->(user_id) {
    return if user_id.nil?

    where(author_id: user_id)
  }

  scope :sort_by_alphabet, -> {
    title = "LOWER(COALESCE(current_translations.title, fallback_translations.title))"

    joins(sanitize_sql_array([
      "LEFT JOIN proposal_translations current_translations " \
        "ON current_translations.proposal_id = proposals.id " \
        "AND current_translations.locale = ? AND current_translations.hidden_at IS NULL " \
      "LEFT JOIN proposal_translations fallback_translations " \
        "ON fallback_translations.proposal_id = proposals.id " \
        "AND fallback_translations.locale = ? AND fallback_translations.hidden_at IS NULL",
      I18n.locale.to_s, I18n.default_locale.to_s
    ])).
    select("proposals.*, #{title}").
    reorder(Arel.sql("#{title} ASC, proposals.id ASC"))
  }
  scope :sort_by_votes_up, -> { reorder(cached_votes_up: :desc, id: :desc) }
  scope :sort_by_hot_score, -> { reorder(hot_score: :desc, id: :desc) }
  scope :sort_by_created_at, -> { reorder(created_at: :desc, id: :desc) }

  scope :seen,                     -> { where.not(ignored_flag_at: nil) }
  scope :unseen,                   -> { where(ignored_flag_at: nil) }

  default_scope { where(draft: false) }
  scope :discard_draft,            -> { published }
  scope :discard_archived,         -> { not_archived }

  scope :for_public_render,        -> {
    includes(:tags)
      .discard_draft
      .discard_archived
      .not_retired
  }

  def sentiment_required?
    super && masterportal_pin_id.blank?
  end

  def self.proposals_orders(user = nil)
    orders = %w[hot_score created_at alphabet votes_up random]
    # orders << "recommendations" if Setting["feature.user.recommendations_on_proposals"] && user&.recommended_proposals
    orders
  end

  def self.scoped_projekt_ids_for_index(current_user)
    Projekt
      .visible_for(current_user)
      .show_in_sidebar_filter
      .joins(:proposal_phases)
      .merge(
        ProjektPhase::ProposalPhase.current.or(ProjektPhase::ProposalPhase.has_resources)
      ).select(:id)
  end

  # Batched equivalent of user.voted_up_for?(proposal), for rendering a list
  # without a query per row.
  def self.up_voted_ids_by(user, proposals)
    return Set.new if user.blank? || proposals.blank?

    user.votes
      .where(votable_type: "Proposal", votable_id: proposals.map(&:id),
             vote_flag: true, vote_scope: nil)
      .pluck(:votable_id)
      .to_set
  end

  def successful?
    cached_votes_up >= custom_votes_needed_for_success
  end

  def self.successful
    ids = Proposal
      .includes(projekt_phase: :settings)
      .select { |proposal| proposal.cached_votes_up >= proposal.custom_votes_needed_for_success }
      .pluck(:id)

    Proposal.where(id: ids)
  end

  def self.unsuccessful
    ids = Proposal
      .includes(projekt_phase: :settings)
      .select { |proposal| proposal.cached_votes_up < proposal.custom_votes_needed_for_success }
      .pluck(:id)

    Proposal.where(id: ids)
  end

  # A phase created before the setting existed, or one whose settings were never
  # backfilled, has no row here. Falling back to the global threshold keeps that
  # from raising in every list that renders a proposal.
  def custom_votes_needed_for_success
    return Proposal.votes_needed_for_success if projekt_phase.blank?

    setting = projekt_phase.settings.find { |phase_setting| phase_setting.key == VOTES_FOR_SUCCESS_KEY }

    return Proposal.votes_needed_for_success if setting.blank?

    setting.value.to_i
  end

  def publish
    update!(published_at: Time.current)
    NotificationServices::NewProposalNotifier.new(id).call
    send_new_actions_notification_on_published
  end

  def editable_by?(user)
    return false unless user
    return false unless editable?
    return false unless projekt_phase.present? && projekt_phase.selectable_by?(user)
    return true if author_id == user.id

    author.official_level > 0 && (author.official_level == user.official_level)
  end

  # Until an admin accepts it, a proposal of a moderated phase stays with its
  # author and staff: admins, moderators and the managers of its project.
  # Lists leave pending proposals out for everybody instead (see base_selection);
  # this answers for the pages and actions of one proposal.
  def pending_acceptance_hidden_from?(user)
    return false if admin_accepted?
    return true if user.nil?
    return false if author_id == user.id
    return false if user.moderator?

    projekt = projekt_phase&.projekt
    !user.administrator? && !(projekt.present? && user.has_pm_permission_to?(:manage, projekt))
  end

  # The proposals a visitor finds on the profile of their author.
  def self.listed_on_profile_of(author)
    base_selection
      .where(author_id: author.id)
      .joins(:projekt_phase)
      .merge(ProjektPhase.with_feature("form.anonimize_authors", "off"))
  end

  def self.for_summary
    groups = Tag.category_names.sort + Geozone.names.sort

    groups.index_with do |group|
      search(group).published.admin_accepted.last_week.sort_by_confidence_score.limit(3)
    end
  end

  def likes
    cached_votes_up
  end

  def dislikes
    cached_votes_down
  end

  def submitted_anonymously?
    projekt_phase.feature?("form.anonimize_authors")
  end

  def conditional_vote_confirmable_for?(user)
    !archived? && super
  end

  protected

    def set_responsible_name
      self.responsible_name = "unregistriered"
    end

    def notify_author_about_official_answer
      return if Setting["proposals.email_on_official_answer"].blank?
      return unless saved_change_to_official_answer?
      return if official_answer.blank?
      return if author.blank? || author.email.blank?

      Mailer.proposal_official_answer(self).deliver_later
    end

  private

    # A draft has never been submitted, so there is nothing to have decided
    # about it yet — publishing one would otherwise read as a moderation
    # decision the moment it flips admin_accepted.
    def notify_whatsapp_moderation_decision
      return if draft?
      return if !saved_change_to_admin_accepted? && !saved_change_to_hidden_at?
      return if !::Whatsapp.enabled?

      Whatsapp::NotifyProposalStatusJob.perform_later(id, "moderation_decision")
    end
end

class MunicipalPlan < ApplicationRecord
  include Mappable
  include Searchable
  include SectionTrackable
  include Memoable
  include Imageable

  STATUSES = %w[draft published archived].freeze

  FIRST_PUBLISHED_VERSION = "1.0".freeze

  MAX_DISTRICTS = 4

  # Everything an Entwurf may still be missing, and has to carry before it leaves Entwurf.
  RELEASE_REQUIRED_FIELDS = %i[
    short_description
    processing_status
    next_steps
    responsible
    map_location
  ].freeze

  # How long a Vorhaben carries the "neu" or "aktualisiert" badge.
  RECENCY_WINDOW = 30.days

  CONTENT_ATTRIBUTES = %w[
    city_wide
    procedure_step_id
    formal_participation
    informal_participation
    contact_name
    contact_phone
    contact_email
    system_mailbox_email
  ].freeze

  AUDITED_ATTRIBUTES = (CONTENT_ATTRIBUTES + %w[
    status
    given_order
    responsible_type
    responsible_id
    released_at
  ]).freeze

  SECTION_TRACKED_ATTRIBUTES = (AUDITED_ATTRIBUTES - %w[given_order released_at]).freeze

  translates :title, touch: true
  translates :short_description, touch: true
  translates :further_information, touch: true
  translates :last_resolution, touch: true
  translates :processing_status, touch: true
  translates :next_steps, touch: true
  translates :costs, touch: true
  translates :formal_participation_reason, touch: true
  translates :informal_participation_reason, touch: true
  translates :contact_role, touch: true
  include Globalizable

  audited only: AUDITED_ATTRIBUTES
  has_associated_audits
  translation_class.class_eval do
    audited associated_with: :globalized_model, only: MunicipalPlan.translated_attribute_names

    def destroy
      run_callbacks :destroy
      true
    end
  end

  belongs_to :responsible, polymorphic: true, optional: true
  belongs_to :procedure_step, class_name: "MunicipalPlan::ProcedureStep", optional: true,
    inverse_of: :municipal_plans
  belongs_to :released_plan, class_name: "MunicipalPlan", optional: true, inverse_of: :working_copy
  has_one :working_copy, class_name: "MunicipalPlan", foreign_key: :released_plan_id,
    dependent: :destroy, inverse_of: :released_plan

  has_many :district_assignments, class_name: "MunicipalPlan::DistrictAssignment", dependent: :destroy,
    inverse_of: :municipal_plan
  has_many :districts, through: :district_assignments
  has_many :topic_assignments, class_name: "MunicipalPlan::TopicAssignment", dependent: :destroy,
    inverse_of: :municipal_plan
  has_many :topics, through: :topic_assignments, source: :topic
  # Links show in the order set in /adm. Before that order existed every link was saved with
  # position 0; the newest of those comes first, so their order no longer changes from one load
  # to the next.
  has_many :links, -> { order(:given_order, id: :desc) }, class_name: "MunicipalPlan::Link",
    dependent: :destroy,
    inverse_of: :municipal_plan

  has_many :notices, -> { order(created_at: :desc) }, class_name: "MunicipalPlan::Notice",
    dependent: :destroy, inverse_of: :municipal_plan

  has_many :projekts, dependent: :nullify, inverse_of: :municipal_plan

  accepts_nested_attributes_for :links, allow_destroy: true

  validates :status, inclusion: { in: STATUSES }
  validates_translation :title, presence: true
  validate :districts_within_limit
  validate :city_wide_without_districts
  validate :procedure_step_exists
  validate :release_requirements, unless: :editable_draft?
  validate :released_plan_is_a_released_version

  before_save :apply_version_rules

  scope :published, -> { where(status: "published") }
  scope :released_versions, -> { where(released_plan_id: nil) }
  scope :archived, -> { where(status: "archived") }
  scope :publicly_visible, -> { where(status: %w[published archived]) }
  STATUS_AUDITS_SQL = <<~SQL.squish.freeze
    SELECT audits.created_at FROM audits
    WHERE audits.auditable_type = 'MunicipalPlan'
      AND audits.auditable_id = municipal_plans.id
      AND audits.audited_changes ? 'status'
  SQL

  scope :changed_since, ->(time) {
    where("municipal_plans.released_at >= :time " \
          "OR EXISTS (#{STATUS_AUDITS_SQL} AND audits.created_at >= :time)", time: time)
  }
  scope :with_last_status_change_at, -> {
    select("municipal_plans.*",
           "(#{STATUS_AUDITS_SQL} ORDER BY audits.created_at DESC LIMIT 1) AS last_status_change_at")
  }
  scope :due_for_archiving, -> { published.released_versions.where(archive_on: ..Date.current) }
  scope :sort_by_content_updated_at, ->(direction = :desc) {
    direction = direction.to_s.casecmp?("asc") ? :asc : :desc

    reorder(arel_table[:content_updated_at].public_send(direction).nulls_last, id: direction)
  }
  scope :newly_added, -> { where(created_at: RECENCY_WINDOW.ago..) }
  scope :recently_updated, -> {
    where(content_updated_at: (Date.current - RECENCY_WINDOW.in_days.to_i)..)
      .where.not(created_at: RECENCY_WINDOW.ago..)
  }
  # Ordered by a correlated subquery rather than a join: a join would drop every plan that has no
  # translation in the current locale, which silently hides plans instead of sorting them.
  scope :sort_by_title, ->(direction = :asc) {
    locale = connection.quote(I18n.locale.to_s)
    direction = direction.to_s.casecmp?("desc") ? "DESC" : "ASC"

    reorder(Arel.sql(<<~SQL.squish))
      (SELECT t.title FROM municipal_plan_translations t
        WHERE t.municipal_plan_id = municipal_plans.id
        ORDER BY (t.locale = #{locale}) DESC, t.id ASC
        LIMIT 1) #{direction} NULLS LAST
    SQL
  }
  scope :assigned_to_officer, ->(officer) {
    return none if officer.blank?

    where(
      "(responsible_type = ? AND responsible_id = ?) OR (responsible_type = ? AND responsible_id IN (?))",
      "MunicipalPlan::Officer", officer.id,
      "MunicipalPlan::OfficerGroup", officer.officer_groups.select(:id)
    )
  }
  scope :sorted, -> { order(Arel.sql("given_order IS NULL, given_order ASC, id ASC")) }

  def draft?
    status == "draft"
  end

  def working_copy?
    released_plan_id.present?
  end

  def submitted_for_release?
    submitted_at.present?
  end

  # The legacy export carries no Kartenposition, so imported Vorhaben are released without one.
  def legacy_record?
    legacy_id.present? || released_plan&.legacy_id.present?
  end

  # What the Sachbearbeitung is still free to leave incomplete: an Entwurf nobody has handed in.
  def editable_draft?
    draft? && !submitted_for_release?
  end

  def published?
    status == "published"
  end

  def archived?
    status == "archived"
  end

  # The minor part is a plain counter: 1.9 is followed by 1.10, never by 2.0. The major part only
  # ever moves from 0 to 1, when the plan is published for the first time.
  def next_version
    "#{major_version}.#{minor_version + 1}"
  end

  def major_version
    version.to_s.split(".", 2).first.to_i
  end

  def minor_version
    version.to_s.split(".", 2).last.to_i
  end

  # "neu" and "aktualisiert" are mutually exclusive: a Vorhaben created inside the window is new,
  # not updated, even though its Aktualisierungsdatum also falls inside it.
  def newly_added?
    created_at.present? && created_at >= RECENCY_WINDOW.ago
  end

  def recently_updated?
    return false if newly_added?
    return false if content_updated_at.blank?

    content_updated_at >= Date.current - RECENCY_WINDOW.in_days.to_i
  end

  def display_updated_on
    (content_updated_at || created_at).to_date
  end

  def last_public_change_at
    last_status_change_at = if has_attribute?(:last_status_change_at)
                              self[:last_status_change_at]&.in_time_zone
                            else
                              audits.where("audited_changes ? 'status'").maximum(:created_at)
                            end

    [released_at, last_status_change_at].compact.max
  end

  def visible_projekts_for(user)
    projekts.visible_for(user).includes(:page)
  end

  # An archived Vorhaben carries no recency badges: its dates lie in the past by definition.
  def badges
    [
      (:new if newly_added? && !archived?),
      (:updated if recently_updated? && !archived?),
      (:formal_participation if formal_participation?),
      (:informal_participation if informal_participation?)
    ].compact
  end

  def sorted_topic_names
    self.class.sort_names(topics.map(&:name))
  end

  # The links as the form shows them, also after a failed save: the association keeps the
  # loaded order and appends links built in that request, so they are sorted by position here,
  # unsaved ones first among equals like the newest.
  def links_in_order
    links.sort_by { |link| [link.given_order.to_i, link.id ? -link.id : -Float::INFINITY] }
  end

  def sorted_district_names
    return [self.class.human_attribute_name(:city_wide)] if city_wide?

    self.class.sort_names(districts.map(&:name_for_display))
  end

  def displayed_map_location
    map_location unless city_wide?
  end

  def procedure_step_label
    procedure_step&.name
  end

  def self.procedure_steps_enabled?
    Setting["municipal_plans.procedure_steps"].present?
  end

  def self.procedure_step_options
    MunicipalPlan::ProcedureStep.includes(:translations).map { |step| [step.name, step.id] }
  end

  def self.sort_names(names)
    names.compact_blank.sort_by { |name| name_sort_key(name) }
  end

  def self.name_sort_key(name)
    I18n.transliterate(name.to_s).downcase
  end

  def self.sort_by_names(plans, names_method, direction = :asc)
    named, unnamed = plans.to_a.partition { |plan| plan.public_send(names_method).any? }

    named = named.each_with_index.sort_by do |plan, index|
      [name_sort_key(plan.public_send(names_method).first), index]
    end.map(&:first)

    (direction.to_s == "desc" ? named.reverse : named) + unnamed
  end

  def searchable_values
    searchable_globalized_values
  end

  def searchable_translations_definitions
    {
      title => "A",
      short_description => "B",
      last_resolution => "C",
      processing_status => "C",
      next_steps => "C",
      further_information => "D"
    }
  end

  def register_content_change!
    update_columns(content_updated_at: Date.current, version: next_version)
  end

  # What tells one picture from another: the stored file and what is said about it. A working
  # copy shares the file of the released Vorhaben, so an untouched picture reads the same on both.
  def image_signature
    return unless image&.attachment&.attached?

    [image.attachment.blob.checksum, image.credits.to_s, image.ai_generated?]
  end

  # Editorial order is neither content nor a release: it is written past validations, callbacks
  # and the Versionsnummer.
  # Archives every Vorhaben whose Archivdatum has come, but only where the instance asked for it.
  def self.apply_due_archiving!
    return [] unless Setting["municipal_plans.auto_archive"].present?

    due_for_archiving.to_a.each { |plan| plan.update!(status: "archived") }
  end

  def self.apply_editorial_order(ordered_ids)
    transaction do
      ordered_ids.each_with_index do |id, index|
        where(id: id).update_all(given_order: index + 1)
      end
    end
  end

  def self.content_attribute_names
    CONTENT_ATTRIBUTES + translated_attribute_names.map(&:to_s)
  end

  def section_tracking_section
    "municipal_plans"
  end

  def section_tracking_user
    nil
  end

  private

    def log_section_activity(action, metadata: {})
      super unless working_copy?
    end

    def log_section_activity_updated
      tracked_changes = saved_changes.keys & SECTION_TRACKED_ATTRIBUTES
      return if tracked_changes.empty?

      log_section_activity("updated", metadata: { "changed_fields" => tracked_changes })
    end

    def content_change?
      (changed & self.class.content_attribute_names).any?
    end

    def apply_version_rules
      self.content_updated_at = Date.current if content_change?

      if becoming_published?
        self.version = FIRST_PUBLISHED_VERSION
      elsif content_change? && !new_record?
        self.version = next_version
      end
    end

    def becoming_published?
      status == "published" && status_changed? && major_version.zero?
    end

    # One Vorhaben carries at most one pending version, never a chain of them.
    def released_plan_is_a_released_version
      return if released_plan.blank? || released_plan.released_plan_id.blank?

      errors.add(:base, I18n.t("activerecord.errors.models.municipal_plan.nested_working_copy"))
    end

    def release_requirements
      RELEASE_REQUIRED_FIELDS.each do |field|
        next if field == :map_location && (legacy_record? || city_wide?)
        next if release_value_present?(public_send(field))

        errors.add(:base, I18n.t("activerecord.errors.models.municipal_plan.release_required",
                                 field: self.class.human_attribute_name(field)))
      end

      districts_are_present
      topics_are_present
    end

    # An emptied CKEditor leaves markup behind, which would otherwise pass as a filled field.
    def release_value_present?(value)
      return value.present? unless value.is_a?(String)

      ActionController::Base.helpers.strip_tags(value).tr("\u00A0", " ").strip.present?
    end

    def topics_are_present
      return if topic_assignments.reject(&:marked_for_destruction?).any?

      errors.add(:base, I18n.t("activerecord.errors.models.municipal_plan.topics_required"))
    end

    def districts_within_limit
      return if district_assignments.reject(&:marked_for_destruction?).size <= MAX_DISTRICTS

      errors.add(:base, I18n.t("activerecord.errors.models.municipal_plan.too_many_districts",
                               count: MAX_DISTRICTS))
    end

    def city_wide_without_districts
      return unless city_wide? && district_assignments.reject(&:marked_for_destruction?).any?

      errors.add(:base, I18n.t("activerecord.errors.models.municipal_plan.city_wide_with_districts"))
    end

    def procedure_step_exists
      return if procedure_step_id.nil? || procedure_step.present?

      errors.add(:procedure_step_id, :inclusion)
    end

    def districts_are_present
      return if city_wide?
      return if district_assignments.reject(&:marked_for_destruction?).any?

      errors.add(:base, I18n.t("activerecord.errors.models.municipal_plan.districts_required"))
    end
end

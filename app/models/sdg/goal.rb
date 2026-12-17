class SDG::Goal < ApplicationRecord
  include SDG::Related

  UN_CODES = (1..17)
  # Own goals share the numeric code column, so filter links and API ids work
  # the same for both lists. Their numbers lie well above the UN goals.
  OWN_CODE_OFFSET = 100
  SHORT_CODE_FORMAT = /\A[[:alnum:]]+\z/
  SHORT_CODE_MAX_LENGTH = 10
  ICON_CONTENT_TYPES = %w[image/png image/jpeg].freeze
  ICON_MAX_BYTE_SIZE = 1.megabyte

  translates :own_title, touch: true
  include Globalizable
  include MachineTranslatable

  has_one_attached :icon

  has_many :targets, dependent: :destroy
  has_many :local_targets, dependent: :destroy

  before_validation :assign_own_code, on: :create, if: :own?
  before_validation :strip_short_code

  validates :code, presence: true, uniqueness: true
  validates :code, inclusion: { in: UN_CODES }, unless: :own?

  validates :own_title, presence: true, unless: :un?
  validates :short_code,
            presence: true,
            length: { maximum: SHORT_CODE_MAX_LENGTH },
            format: { with: SHORT_CODE_FORMAT, allow_blank: true },
            uniqueness: { case_sensitive: false, allow_blank: true },
            if: :own?
  validate :validate_icon, if: :own?

  scope :own, -> { where(own: true) }
  scope :active, -> { where(own: SDG.own_goals?) }
  scope :hidden, -> { where.not(own: SDG.own_goals?) }
  scope :sorted, -> { order(:position, :code) }
  scope :with_presentation, -> { includes(:translations, icon_attachment: :blob) }

  def self.[](code)
    find_by!(code: code)
  end

  # The active goals for the codes people and the AI import see: "Ö1" for an
  # own goal, "11" for a UN goal.
  def self.active_with_display_codes(codes)
    column = SDG.own_goals? ? :short_code : :code

    active.where(column => codes).sorted
  end

  def self.order_records(ordered_ids)
    transaction do
      ordered_ids.each_with_index do |id, index|
        own.find(id).update_columns(position: index + 1, updated_at: Time.current)
      end
    end
  end

  def un?
    !own?
  end

  def active?
    own? == SDG.own_goals?
  end

  def title
    own? ? own_title : I18n.t("sdg.goals.goal_#{code}.title")
  end
  alias_method :long_title, :title

  def display_code
    own? ? short_code : code.to_s
  end

  def code_and_title
    own? ? "#{short_code} #{own_title}" : super
  end

  # Own goals are compared by the order set in /adm, see SDG::Related#<=>.
  def subcodes
    own? ? [position, code] : super
  end

  # SDG::Related makes goals comparable by their order. The order of own goals can
  # change, so the same goal has to stay equal to a copy loaded before the change.
  def ==(other)
    return super if !own? || !other.is_a?(SDG::Goal)

    equal?(other) || (persisted? && id == other.id)
  end

  def title_in_two_lines
    I18n.t("sdg.goals.goal_#{code}.title_in_two_lines")
  end

  def description
    I18n.t("sdg.goals.goal_#{code}.description")
  end

  def icon_path
    return if !icon.attached? || !icon.blob.persisted?

    Rails.application.routes.url_helpers.blob_asset_path(icon.key)
  end

  # Moves the goal to the given place in the list and closes the gap it leaves.
  def move_to(place)
    ids = self.class.own.where.not(id: id).sorted.ids
    ids.insert((place.to_i - 1).clamp(0, ids.size), id)

    self.class.order_records(ids)
    reload
  end

  # The place in the list, counted from 1, whatever gaps deletions left.
  def place
    return if new_record?

    self.class.own.sorted.ids.index(id) + 1
  end

  # A rejected upload has no file to show when the form is rendered again.
  def discard_pending_icon
    attachment_changes.delete("icon")
  end

  private

    # The code follows the id, because the database never hands out an id twice.
    # Evaluation reports keep the code and must not find another goal under it later.
    def assign_own_code
      self.id ||= self.class.connection.select_value("SELECT nextval('#{self.class.sequence_name}')")
      self.code ||= OWN_CODE_OFFSET + id
      self.position = self.class.own.maximum(:position).to_i + 1 if position.to_i.zero?
    end

    def strip_short_code
      self.short_code = short_code.to_s.strip.presence
    end

    def validate_icon
      if !icon.attached?
        errors.add(:icon, :blank)
      elsif ICON_CONTENT_TYPES.exclude?(icon.blob.content_type)
        errors.add(:icon, :invalid_content_type)
      elsif icon.blob.byte_size > ICON_MAX_BYTE_SIZE
        errors.add(:icon, :too_large)
      end
    end
end

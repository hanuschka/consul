class ProjektPointOfInterestPin < ApplicationRecord
  include Mappable
  include MarkedAreasValidation
  include Imageable

  # Citizens describe their pin in a short text, staff without a limit.
  SHORT_TEXT_MAX_LENGTH = 150

  translates :title, :description, touch: true
  include Globalizable

  # Thumbs up and down, stored as votes like the supports of comments. The
  # counts are written straight to their columns: a rating neither runs the
  # validations of the pin nor marks it as edited.
  acts_as_votable cacheable_strategy: :update_columns
  RATING_VALUES = %w[up down].freeze

  belongs_to :projekt_phase
  belongs_to :author, class_name: "User"
  belongs_to :projekt_point_of_interest_category, optional: true
  belongs_to :masterportal_pin, optional: true

  scope :ordered, -> { order(created_at: :desc) }
  scope :by_categories, -> (category_ids) {
    return if category_ids.blank?

    where(projekt_point_of_interest_category_id: category_ids)
  }
  scope :masterportal_linked, -> { where.not(masterportal_pin_id: nil) }
  scope :user_created, -> { where(masterportal_pin_id: nil) }
  scope :staff_created, -> { where(created_by_staff: true) }
  scope :citizen_created, -> { where(created_by_staff: false) }

  # Set where a place is entered on the sheet of the new design: there the category
  # and the mark on the map are required.
  attr_accessor :entered_in_sheet

  validates :author, presence: true
  validate :validate_sheet_entries, if: :entered_in_sheet
  validate :validate_short_text_length, unless: :created_by_staff?
  validate :validate_category_of_phase, if: :projekt_point_of_interest_category
  validate :validate_max_point_of_interest_pins_per_user, if: :require_user_pin_limit?
  validates :external_source, presence: true, if: :external_id?
  validates :external_id, uniqueness: { scope: [:projekt_phase_id, :external_source] }, allow_nil: true

  # Extra feature properties for the GeoJSON download in /adm; the map payload
  # stays without them.
  def geojson_export_properties
    {
      "title" => title.presence,
      "address" => address.presence,
      "description" => description.presence,
      "category" => projekt_point_of_interest_category&.name,
      "created_by_staff" => created_by_staff
    }.compact
  end

  # One rating per participant: a new one replaces the old one. Whether the
  # participant may rate at all is the caller's question (rating_permission_problem).
  # The lock on the pin keeps parallel requests from adding a second vote and
  # from writing outdated counts.
  def rate!(user, value)
    raise ArgumentError, "unknown rating #{value.inspect}" unless value.in?(RATING_VALUES)
    raise ArgumentError, "thumbs down is switched off" if value == "down" && projekt_phase.ratings_up_only?

    with_lock { vote_by(voter: user, vote: value == "up" ? "yes" : "no") }
  end

  def withdraw_rating!(user)
    with_lock { unvote_by(user) }
  end

  def rating_for(user)
    return if user.blank? || user.new_record?

    { true => "up", false => "down" }[votes_for.where(voter: user).pick(:vote_flag)]
  end

  # With only thumbs up offered, thumbs down already given stay stored but are
  # neither shown nor counted.
  def rating_counts
    { up: cached_votes_up, down: (projekt_phase.ratings_up_only? ? nil : cached_votes_down) }
  end

  # Whether the map of the pin carries at least one mark. Before the pin is saved the
  # marks still are the text the form sent.
  def place_marked?
    return false if map_location.blank? || map_location.marked_for_destruction?

    features = map_location.features
    features = JSON.parse(features) if features.is_a?(String)
    return false unless features.is_a?(Hash)

    features["type"] == "Feature" || features["features"].present?
  rescue JSON::ParserError
    false
  end

  private

  def validate_sheet_entries
    if projekt_point_of_interest_category_id.blank? &&
        projekt_phase&.active_projekt_point_of_interest_categories&.any?
      errors.add(:projekt_point_of_interest_category, :blank)
    end

    errors.add(:map_location, :blank) unless place_marked?
  end

  def validate_category_of_phase
    return if projekt_point_of_interest_category.projekt_phase_id == projekt_phase_id

    errors.add(:projekt_point_of_interest_category, :inclusion)
  end

  def validate_short_text_length
    # Browsers send a line break as CRLF but count it as one character.
    return if description.to_s.gsub("\r\n", "\n").length <= SHORT_TEXT_MAX_LENGTH

    errors.add(:description, :too_long, count: SHORT_TEXT_MAX_LENGTH)
  end

  # The limit is for citizens setting new pins; editing a pin and places set by
  # the administration do not count against it.
  def require_user_pin_limit?
    new_record? && !created_by_staff? && masterportal_pin_id.blank?
  end

  def validate_max_point_of_interest_pins_per_user
    max_pins_per_user_value = projekt_phase.settings.find_by(key: "option.general.max_number_of_pins_per_user")&.value
    max_pins_per_user_int = Integer(max_pins_per_user_value) rescue nil

    if max_pins_per_user_int.present?
      number_of_pins_created_by_author = projekt_phase.projekt_point_of_interest_pins.where(author_id: author_id).count

      if number_of_pins_created_by_author >= max_pins_per_user_value.to_i
        errors.add(
          :base,
          "Maximale Anzahl von Pins pro Benutzer. Sie können für den aktuellen Benutzer nicht mehr als #{max_pins_per_user_value} hinzufügen."
        )
      end
    end
  end
end

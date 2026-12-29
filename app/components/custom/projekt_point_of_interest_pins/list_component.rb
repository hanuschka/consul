# frozen_string_literal: true

# The places of a phase as a list beside the map (decided 09.12.2026,
# galerie/ort-von-interesse). The list holds exactly the places the map draws, so the
# category buttons above filter both alike; it takes them from the features of the map and
# shows the newest first. The first ten stand open, the others behind "Weitere Orte zeigen".
# A row opens the popup of its place on the map (custom/dt_places.js) and carries the
# rating, which is out of reach for keyboard and screen reader on the map itself.
class ProjektPointOfInterestPins::ListComponent < ApplicationComponent
  VISIBLE = 10
  RESOURCE_TYPE = MapData::PointOfInterestPhase::RESOURCE_TYPE
  TEXTS = "custom.projekt_point_of_interest_pins.list"

  def initialize(projekt_phase:, features:)
    @projekt_phase = projekt_phase
    @features = features
  end

  def pins
    @pins ||= @projekt_phase.projekt_point_of_interest_pins
                            .where(id: styles.keys)
                            .includes(:projekt_point_of_interest_category, :translations,
                                      image: { attachment_attachment: :blob })
                            .order(created_at: :desc, id: :desc)
                            .to_a
  end

  def first_pins
    pins.first(VISIBLE)
  end

  def more_pins
    pins.drop(VISIBLE)
  end

  def filtered?
    Array(params[:category_ids]).compact_blank.any?
  end

  def heading
    return text("heading", count: pins.size) unless filtered?

    text("heading_filtered", shown: pins.size, count: [total, pins.size].max)
  end

  def empty_sentence
    return text("empty_filtered") if filtered?

    text("empty_first") if @projekt_phase.feature?("general.users_can_create_pins")
  end

  def row(pin)
    ProjektPointOfInterestPins::RowComponent.new(pin: pin, style: styles[pin.id], rating: rating(pin))
  end

  def ratings?
    @projekt_phase.ratings_enabled?
  end

  # Why the visitor cannot rate, with the links that help. A row shows it when one of its
  # thumbs is pressed.
  def rating_reason_html
    helpers.pin_rating_problem_html(rating_problem, @projekt_phase) if ratings?
  end

  def rating_labels
    scope = PinRatingsHelper::PIN_RATING_LABELS_SCOPE

    %w[up down failed].index_with { |key| t("#{scope}.#{key}") }
  end

  def text(key, **options)
    t("#{TEXTS}.#{key}", **options)
  end

  private

    # Colour and symbol the map draws each place with, by the id of the place.
    def styles
      @styles ||= feature_list.each_with_object({}) do |feature, found|
        properties = feature["properties"] || feature[:properties] || {}
        next if properties["resource_type"] != RESOURCE_TYPE

        found[properties["id"]] ||= properties.slice("feature_color", "feature_icon_name")
      end
    end

    def feature_list
      list = @features.is_a?(Hash) ? (@features[:features] || @features["features"]) : @features

      Array(list)
    end

    def total
      @projekt_phase.projekt_point_of_interest_pins.count
    end

    def rating(pin)
      return unless ratings?

      counts = pin.rating_counts

      { up: counts[:up].to_i, down: counts[:down]&.to_i, mine: my_ratings[pin.id], can_rate: rating_problem.blank? }
    end

    def rating_problem
      return @rating_problem if defined?(@rating_problem)

      @rating_problem = @projekt_phase.rating_permission_problem(helpers.current_user)
    end

    # The visitor's own thumbs for all rows in one query.
    def my_ratings
      @my_ratings ||= begin
        user = helpers.current_user

        if user.blank? || user.new_record? || pins.empty?
          {}
        else
          ActsAsVotable::Vote.where(votable_type: "ProjektPointOfInterestPin", votable_id: pins.map(&:id),
                                    voter_type: "User", voter_id: user.id)
                             .pluck(:votable_id, :vote_flag)
                             .to_h { |id, flag| [id, flag ? "up" : "down"] }
                             .reject { |_id, side| side == "down" && @projekt_phase.ratings_up_only? }
        end
      end
    end
end

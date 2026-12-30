class ProjektPhase::PointOfInterestPhase < ProjektPhase
  has_many :projekt_point_of_interest_categories, foreign_key: :projekt_phase_id,
    dependent: :destroy, inverse_of: :projekt_phase
  has_many :projekt_point_of_interest_pins, foreign_key: :projekt_phase_id,
    dependent: :destroy, inverse_of: :projekt_phase

  after_create :copy_map_settings_from_projekt

  def phase_activated?
    active?
  end

  def name
    "point_of_interest_phase"
  end

  # The button that creates a place: on a phone it stands in the fixed bar at the bottom, as
  # the create buttons of the other phases do. None where only staff set the places.
  def sidebar_cta_kind
    :new_button if feature?("general.users_can_create_pins")
  end

  def resources_name
    "projekt_point_of_interest_pins"
  end

  def resource_count
    projekt_point_of_interest_pins.count
  end

  def admin_nav_bar_items
    %w[duration naming restrictions map projekt_point_of_interest_categories projekt_point_of_interest_pins general_settings map_resources_overview]
  end

  def settings_in_tabs
    {
      "option.general.max_pins_per_user" => :number_field
    }
  end

  def safe_to_destroy?
    projekt_point_of_interest_pins.empty?
  end

  def max_pins_per_user
    option("general.max_number_of_pins_per_user").to_i
  end

  # The place the permission check is asked from when a participant rates a
  # pin; it shares its texts with the supports of other contributions.
  RATING_LOCATION = :votes_component

  def ratings_enabled?
    feature?("general.pin_ratings")
  end

  def ratings_up_only?
    ratings_enabled? && feature?("general.pin_ratings_up_only")
  end

  # Rating a pin is participation in the phase like any other, but it does not
  # depend on whether citizens may set pins themselves or on the pin limit.
  def rating_permission_problem(user)
    permission_problem(user, location: RATING_LOCATION)
  end

  private

    def phase_specific_permission_problems(user, location)
      return :organization if user.organization?
      return if location == RATING_LOCATION

      :max_pins_reached if max_pins_reached?(user)
    end

    def phase_state_permission_problem(location)
      return if location == RATING_LOCATION

      :not_enabled unless feature?("general.users_can_create_pins")
    end

    def max_pins_reached?(user)
      return false if max_pins_per_user.zero?

      projekt_point_of_interest_pins.where(author: user).count >= max_pins_per_user
    end
end

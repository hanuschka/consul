class Pages::Projekts::PhaseSummaryComponent < ApplicationComponent
  delegate :format_date, :format_date_range, :format_budget_phase_duration,
           :phase_user_status_restriction_name, :phase_geo_restriction_name, :phase_age_restriction_name,
           :phase_extended_geozone_restriction_name, :phase_individual_group_value_restriction_name, to: :helpers
  attr_reader :phase

  # The time of a phase and who may take part, as the head of the phase and the list of all
  # phases tell it. restrictions: false leaves only the time.
  def initialize(phase, restrictions: true)
    @phase = phase
    @restrictions = restrictions
  end

  private

    def restrictions?
      @restrictions && phase.regular?
    end
end

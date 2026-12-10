class Pages::Projekts::PhaseSummaryComponent < ApplicationComponent
  delegate :format_date, :format_date_range, :format_budget_phase_duration,
           :phase_user_status_restriction_name, :phase_geo_restriction_name, :phase_age_restriction_name,
           :phase_extended_geozone_restriction_name, :phase_individual_group_value_restriction_name, to: :helpers
  attr_reader :phase

  # Which time a phase tells: the date of its last milestone, notification, event or livestream,
  # the step of its budget, the range from its start to its end, or none.
  def self.time_kind(phase)
    if phase.is_a?(ProjektPhase::MilestonePhase) && phase.milestones.any?
      :milestone
    elsif phase.is_a?(ProjektPhase::ProjektNotificationPhase) && phase.projekt_notifications.any?
      :notification
    elsif phase.is_a?(ProjektPhase::EventPhase) && phase.tab_date.present?
      :event
    elsif phase.is_a?(ProjektPhase::LivestreamPhase) && phase.projekt_livestreams.any?
      :livestream
    elsif phase.is_a?(ProjektPhase::BudgetPhase) && phase.budget.present?
      :budget
    elsif phase.start_date.present? && (phase.regular? || phase.is_a?(ProjektPhase::MitmachboxPhase))
      :range
    else
      :none
    end
  end

  # The time of a phase and who may take part, as the head of the phase and the list of all
  # phases tell it. restrictions: false leaves only the time, time: false only who may take
  # part (the head with its time line tells the time itself).
  def initialize(phase, restrictions: true, time: true)
    @phase = phase
    @restrictions = restrictions
    @time = time
  end

  private

    def time?
      @time
    end

    def time_kind
      self.class.time_kind(phase)
    end

    def restrictions?
      @restrictions && phase.regular?
    end
end

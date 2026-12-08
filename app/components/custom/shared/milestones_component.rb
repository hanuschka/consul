# frozen_string_literal: true

# The milestones of a phase or of an entry (decided 08.12.2026, galerie/meilensteine): a
# card with the progress, below it the timeline. In the milestone phase of a project page
# they stand open, on the page of a proposal, an investment or a report inside a section
# that folds.
class Shared::MilestonesComponent < ApplicationComponent
  def initialize(milestones:, milestoneable:)
    @milestones = milestones
    @milestoneable = milestoneable
  end

  def phase?
    @milestoneable.is_a?(ProjektPhase::MilestonePhase)
  end

  def ordered_milestones
    return @milestones unless phase?

    order = @milestoneable.settings.find_by(key: "feature.general.newest_first")&.value.present? ? :desc : :asc
    @milestones.order_by_publication_date(order)
  end

  def opened_by_default?
    @milestoneable.class.name.in? %w[Proposal DeficiencyReport Budget::Investment]
  end

  def primary_bar
    return @primary_bar if defined?(@primary_bar)

    @primary_bar = @milestoneable.primary_progress_bar
  end

  # As before, the parts are shown only below a bar for the whole.
  def secondary_bars
    primary_bar ? @milestoneable.secondary_progress_bars.to_a : []
  end

  def percent(bar)
    number_to_percentage(bar.percentage, precision: 0)
  end

  # Nothing to show: only the phase says so, an entry leaves the section out.
  def empty?
    phase? && primary_bar.nil? && ordered_milestones.none?
  end

  # Below the name of the phase (h2) or the head of the folding section (h3).
  def heading_tag
    phase? ? :h3 : :h4
  end

  # The timeline needs a heading of its own only below the progress card. Without that card
  # the name of the phase says it (the heading stays for screen readers), the folding
  # section has it in its head.
  def timeline_heading_classes
    primary_bar ? "dt-milestones--title" : "dt-milestones--title show-for-sr"
  end

  def timeline_heading?
    primary_bar.present? || phase?
  end

  def dom_suffix
    "#{@milestoneable.class.model_name.param_key}_#{@milestoneable.id}"
  end
end

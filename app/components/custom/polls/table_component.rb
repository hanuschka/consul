# frozen_string_literal: true

# The table of the polls: Abstimmung, Projekt, Zeitraum, Stand and the button of the tile
# (take part, the results, a preview). On a phone the state stands right of the title.
class Polls::TableComponent < Resources::List::TableComponent
  ACTION_ICONS = Polls::ListItemComponent::ACTION_ICONS

  def columns
    @columns ||= [
      column(:title, t("custom.list_views.columns.poll")),
      column(:projekt, t("custom.list_views.columns.projekt"), phone: :meta),
      column(:period, t("custom.list_views.columns.period"), phone: :meta),
      column(:state, t("custom.list_views.columns.state"), phone: :value),
      column(:action)
    ]
  end

  def default_caption
    t("custom.list_views.captions.polls")
  end

  def title(poll)
    poll.title
  end

  def url(poll)
    helpers.poll_path(poll.id)
  end

  def cell_projekt(poll)
    quiet(poll.projekt&.page&.title)
  end

  def cell_period(poll)
    phase = poll.projekt_phase
    quiet(helpers.format_date_range(phase.start_date, phase.end_date,
                                    separator: t("custom.polls.poll.date.to"), date_format: :date_only))
  end

  def cell_state(poll)
    phase = poll.projekt_phase
    if phase&.current?
      status(t("custom.list_views.states.running"), :green)
    elsif phase&.expired?
      status(t("custom.list_views.states.ended"), :grey)
    else
      status(t("custom.list_views.states.upcoming"), :orange)
    end
  end

  # The button of the tile: take part while the poll runs, a look once taken part, the
  # results after the end, a preview before the start.
  def cell_action(poll)
    action = action(poll)
    helpers.link_to_poll(action_label(poll, action), poll, class_name: "dt-card-action -#{action}")
  end

  private

    def action(poll)
      phase = poll.projekt_phase
      if phase&.current?
        helpers.current_user.present? && poll.voted_by?(helpers.current_user) ? :done : :participate
      elsif phase&.expired?
        :results
      else
        :preview
      end
    end

    def action_label(poll, action)
      icon = tag.i(class: "fas #{ACTION_ICONS.fetch(action)}", aria: { hidden: true })
      words = action == :done ? t("custom.polls.poll.participated") : button_text(poll)

      parts = action == :participate ? [words, icon] : [icon, words]
      tag.span(safe_join(parts), class: "dt-card-action--label")
    end

    def button_text(poll)
      phase = poll.projekt_phase
      if phase&.current?
        phase.cta_button_name.presence || t("custom.polls.poll.phase_current_button")
      elsif phase&.expired?
        phase.cta_button_name.presence || t("custom.polls.poll.phase_expired_button")
      else
        t("custom.polls.poll.phase_not_started_button")
      end
    end
end

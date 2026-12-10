# frozen_string_literal: true

class Polls::ListItemComponent < ApplicationComponent
  ACTION_ICONS = { participate: "fa-arrow-right", done: "fa-check", results: "fa-chart-bar",
                   preview: "fa-eye" }.freeze

  delegate :link_to_poll, :current_user, to: :helpers
  attr_reader :poll, :projekt_phase

  def initialize(poll:, hide_projekt_breadcrumb: false)
    @poll = poll
    @hide_projekt_breadcrumb = hide_projekt_breadcrumb
    @projekt_phase = poll.projekt_phase
  end

  def component_attributes
    {
      resource: @poll,
      projekt: @hide_projekt_breadcrumb ? nil : poll.projekt,
      title: poll.title,
      description: projekt_phase.description,
      url: poll_path,
      header_in_row: false
    }
  end

  # When the poll runs, for the status line of a row: a past end as a short date.
  def row_period
    helpers.format_date_range(projekt_phase.start_date, projekt_phase.end_date,
                              separator: t("custom.polls.poll.date.to"), date_format: :date_only)
  end

  # What the card offers: to take part while the poll runs, a look at it once
  # the visitor has taken part, its results after the end, a preview before
  # the start.
  def action
    @action ||= if projekt_phase&.current?
                  participated? ? :done : :participate
                elsif projekt_phase&.expired?
                  :results
                else
                  :preview
                end
  end

  # Taking part points forward, everything else says first what it is.
  def action_label
    icon = tag.i(class: "fas #{ACTION_ICONS.fetch(action)}", aria: { hidden: true })
    words = action == :done ? t("custom.polls.poll.participated") : button_text

    tag.span(safe_join(action == :participate ? [words, icon] : [icon, words]),
             class: "dt-card-action--label")
  end

  private

    def participated?
      current_user.present? && poll.voted_by?(current_user)
    end

    def poll_path
      helpers.poll_path(poll.id)
    end

    def button_text
      if poll&.projekt_phase&.current?
        poll&.projekt_phase&.cta_button_name.presence ||
          t("custom.polls.poll.phase_current_button")
      elsif poll&.projekt_phase&.expired?
        poll&.projekt_phase&.cta_button_name.presence ||
          t("custom.polls.poll.phase_expired_button")
      else
        t("custom.polls.poll.phase_not_started_button")
      end
    end
end

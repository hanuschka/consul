# frozen_string_literal: true

# What a list shows instead of its entries (decided 04.12.2026, galerie/leere-zustaende):
# one card with a symbol, a title, a sentence and at most one button, the same for every
# list. It knows two cases. Nothing there yet: optionally with the button that creates an
# entry, which the caller passes only for whoever may create one. Nothing matches the
# search or the filters: with the way back to the unfiltered list.
#
#   render Resources::List::EmptyComponent.new(kind: :contributions)
#
#   render Resources::List::EmptyComponent.new(kind: :reports) do |empty|
#     empty.with_action { ...the button that creates a report... }
#   end
#
# kind names the texts under custom.empty_states.kinds. Whether the list is filtered is
# read from the address unless the caller says so. Inside a phase tab of a project page
# the caller passes projekt_phase, so the way back reloads only the tab.
# text: is the older call with one bare line; it gets the same card without a sentence.
# sentence: a sentence of the caller instead of the one of the kind (a text that an
# instance can change elsewhere); with text: it stands below that line.
# icon: a symbol of the caller for a card without a kind (e.g. the card in place of a
# formular that somebody may not fill in).
class Resources::List::EmptyComponent < ApplicationComponent
  # Parts of an address that choose nothing: sorting, page, view, and what a phase tab adds.
  NEUTRAL_PARAMS = %w[order page locale view projekt_phase_id section proposal_view_mode
                      keep_scroll utf8 commit format _].freeze
  # What the way back keeps.
  KEPT_PARAMS = %w[order].freeze

  ICONS = {
    "contributions" => "lightbulb",
    "budget_informing" => "calendar-alt",
    "polls" => "check-square",
    "projekts" => "folder-open",
    "reports" => "map-marker-alt",
    "plans" => "clipboard-list",
    "plans_archive" => "archive",
    "offers" => "hand-holding-heart",
    "events" => "calendar-alt",
    "activity" => "comments",
    "public_activity" => "comments",
    "private_activity" => "lock"
  }.freeze
  DEFAULT_ICON = "inbox"
  FILTERED_ICON = "search"

  renders_one :action

  def initialize(kind: nil, text: nil, sentence: nil, icon: nil, filtered: nil, reset_url: nil, projekt_phase: nil)
    @kind = kind&.to_s
    @text = text
    @sentence = sentence
    @icon = icon
    @filtered = filtered
    @reset_url = reset_url
    @projekt_phase = projekt_phase
  end

  def render?
    @kind.present? || @text.present?
  end

  def filtered?
    return @filtered unless @filtered.nil?

    @kind.present? && request.query_parameters.except(*NEUTRAL_PARAMS).values.any?(&:present?)
  end

  def title
    return @text if @kind.blank?

    t("custom.empty_states.kinds.#{@kind}.#{filtered? ? "no_matches_title" : "title"}")
  end

  def sentence
    return @sentence.presence if @kind.blank?
    return t("custom.empty_states.no_matches_text") if filtered?
    return @sentence if @sentence.present?

    t("custom.empty_states.kinds.#{@kind}.text", default: "").presence
  end

  def icon
    return FILTERED_ICON if filtered?

    @icon.presence || ICONS.fetch(@kind.to_s, DEFAULT_ICON)
  end

  def action_html
    return if filtered? || !action?

    html = action.to_s

    html if html.strip.present?
  end

  private

    def class_names
      ["list-empty", "js-list-empty", ("-filtered" if filtered?)].compact.join(" ")
    end

    def kept_params
      request.query_parameters.slice(*KEPT_PARAMS).compact_blank.symbolize_keys
    end

    # The address of the whole page without search and filters.
    def reset_url
      return @reset_url if @reset_url.present?

      if @projekt_phase.present?
        page_path(@projekt_phase.projekt.page.slug, projekt_phase_id: @projekt_phase.id, **kept_params)
      else
        [request.path, kept_params.to_query.presence].compact.join("?")
      end
    end

    # Inside a phase tab only the tab is asked for; the address bar gets the whole page.
    def reset_link_options
      return [reset_url, { class: "button -grey js-list-empty-reset" }] if @projekt_phase.blank?

      tab_url = projekt_phase_footer_tab_page_path(@projekt_phase.projekt.page, @projekt_phase.id,
                                                   **kept_params, keep_scroll: true)

      [tab_url, { class: "button -grey js-list-empty-reset js-remote-link-push-state",
                  remote: true, data: { footer_tab_back_url: reset_url }}]
    end
end

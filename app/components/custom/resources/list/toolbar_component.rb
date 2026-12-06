# frozen_string_literal: true

# The head of a list (decided 04.12.2026, galerie/phasenseite): one bar as a card with the
# search, the sorting, the switch of the map, the switch of the view and the button that
# creates an entry, in the line of the search the number of entries and the chosen filters
# (05.12.2026). The bar stays in view while the list scrolls; on a phone only the search and
# the button "Filter" stay, the chosen filters stand in a line below and the number of entries
# is not shown (a screen reader still reads it).
#
# Inside the list (Resources::List::BaseComponent#with_toolbar), or on its own above a map
# and the columns of a page. On its own it reads the view of the list itself (view_cookie:,
# wide_by_default:).
#
# map: the switch of a Resources::List::MapPanelComponent, as that component takes it
#   ({ id:, cookie:, collapsed_by_default: }).
# count:, kind:, total: "6 Beiträge", with total: and fewer hits "2 von 6 Beiträgen".
# search_placeholder: what the search names (custom.list_toolbar.search_placeholder):
#   :contributions where the backend can rename the module (a phase, the Mängelmelder, the
#   Angebotslandkarte), else the fixed name of the list (Tobias, 05.12.2026).
# action_on_phone: false where another fixed bar at the bottom of a phone carries the button.
#   Otherwise the button of this bar becomes that fixed bar (Mobile::FixedBottomActionComponent
#   gives the look).
class Resources::List::ToolbarComponent < ApplicationComponent
  KINDS = %i[entries contributions polls projekts reports plans offers events].freeze
  SEARCHES = %i[contributions proposals debates polls ideas projekts plans events].freeze

  renders_one :action

  def initialize(
    i18n_namespace: nil,
    filters: nil,
    current_filter: nil,
    param: "filter",
    text_search_enabled: false,
    remote_url: nil,
    hide_view_mode_button: false,
    in_projekt_footer_tab: false,
    wide: nil,
    view_cookie: nil,
    wide_by_default: false,
    view_switch_on_narrow: true,
    map: nil,
    count: nil,
    total: nil,
    kind: :entries,
    action_on_phone: true,
    search_placeholder: nil
  )
    @i18n_namespace = i18n_namespace
    @filters = filters
    @current_filter = current_filter
    @param = param
    @text_search_enabled = text_search_enabled
    @remote_url = remote_url
    @hide_view_mode_button = hide_view_mode_button
    @in_projekt_footer_tab = in_projekt_footer_tab
    @wide = wide
    @view_cookie = view_cookie
    @wide_by_default = wide_by_default
    @view_switch_on_narrow = view_switch_on_narrow
    @map = map
    @count = count
    @total = total
    @kind = KINDS.include?(kind) ? kind : :entries
    @action_on_phone = action_on_phone
    @search_placeholder = search_placeholder
  end

  def render?
    search? || controls? || action? || !@count.nil?
  end

  def search?
    @text_search_enabled && @i18n_namespace.present?
  end

  def search_placeholder
    return unless SEARCHES.include?(@search_placeholder)

    t("custom.list_toolbar.search_placeholder.#{@search_placeholder}")
  end

  def sorting?
    @filters.present?
  end

  def show_view_mode_button?
    !@hide_view_mode_button
  end

  def map_switch?
    @map.present?
  end

  def controls?
    sorting? || map_switch? || show_view_mode_button?
  end

  def filter_title
    if @param == "order"
      t("custom.shared.sort_by")
    elsif @param == "filter"
      t("custom.shared.filter_by")
    end
  end

  def selected_filter_option
    return if @filters.blank?

    @filters.find { |filter| filter == @current_filter }
  end

  def wide?
    return @wide unless @wide.nil?

    Resources::List::BaseComponent.wide?(helpers.cookies, view_cookie, @wide_by_default)
  end

  def switch_view_mode_label
    if wide?
      t("custom.accessibility.shared.switch-view-button.to-tile")
    else
      t("custom.accessibility.shared.switch-view-button.to-list")
    end
  end

  def map_collapsed?
    Resources::List::MapPanelComponent.collapsed?(helpers.cookies, **@map.slice(:cookie, :collapsed_by_default))
  end

  def count_text
    return if @count.nil?

    if @total.present? && @total > @count
      t("custom.list_toolbar.count_of.#{@kind}", count: @count, total: @total)
    else
      t("custom.list_toolbar.count.#{@kind}", count: @count)
    end
  end

  def head_classes
    classes = ["list-head", "js-list-head"]
    classes << "-wide" if wide?
    classes << "-without-search" unless search?
    classes << "-view-switch-wide-only" unless @view_switch_on_narrow
    classes.join(" ")
  end

  def head_data
    page_specific_view_cookie? ? { view_cookie: view_cookie } : {}
  end

  # On a phone the button stands in the fixed bar at the bottom: the bar another part of the
  # page brings along, or this one.
  def action_classes
    classes = ["list-toolbar--action"]
    classes << (@action_on_phone ? "mobile-fixed-on-bottom-action" : "hide-on-small-tablet")
    classes.join(" ")
  end

  private

    def view_cookie
      @view_cookie.presence || Resources::List::BaseComponent::DEFAULT_VIEW_COOKIE
    end

    def page_specific_view_cookie?
      view_cookie != Resources::List::BaseComponent::DEFAULT_VIEW_COOKIE
    end
end

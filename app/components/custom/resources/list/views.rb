# frozen_string_literal: true

# The views a list offers and the one in use (decided 06.12.2026, galerie/listen-ansichten):
# tiles, rows (the tiles laid out as rows, class -wide) and a table. The list
# (Resources::List::BaseComponent) and its switch (Resources::List::ToolbarComponent) ask
# the same object, so both say the same.
#
# available: the views in the order of the switch. A standard view by its key ("tiles",
#   "rows", "table"), a view of its own as a hash: { key:, icon:, label:, markup: }.
#   icon is the class of a Font Awesome icon ("far fa-calendar-alt"), label the name the
#   switch reads out. markup says which views share their markup: the switch changes
#   between those without loading the page again (tiles and rows are both the items of the
#   list). A view of its own has a markup of its own unless it names one.
# default: the view until a visitor chooses one (the setting of the module), else the first.
# cookie: where the choice is kept, for a year. Lists with the same cookie follow each other.
#
# A choice the list does not offer falls back: the table to the rows, anything else to the
# default.
class Resources::List::Views
  DEFAULT_COOKIE = "resources_view"
  STANDARD = {
    "tiles" => { icon: "fas fa-th-large", markup: "items" },
    "rows" => { icon: "fas fa-table", markup: "items" },
    "table" => { icon: "fas fa-bars", markup: "table" }
  }.freeze
  TILES_AND_ROWS = %w[tiles rows].freeze
  ALL = %w[tiles rows table].freeze
  FALLBACKS = { "table" => "rows" }.freeze
  # A start view saved before the three views: "list" was the table of plans and offers.
  LEGACY = { "list" => "table" }.freeze

  View = Struct.new(:key, :icon, :label, :markup, keyword_init: true)

  attr_reader :cookie

  def initialize(cookies, available: TILES_AND_ROWS, default: nil, cookie: nil)
    @cookies = cookies
    @available = Array(available)
    @default = LEGACY.fetch(default.to_s, default.to_s)
    @cookie = cookie.presence || DEFAULT_COOKIE
  end

  def options
    @options ||= @available.map { |view| build(view) }.uniq(&:key)
  end

  def keys
    options.map(&:key)
  end

  def offered?(key)
    keys.include?(key.to_s)
  end

  # Only one view: there is nothing to switch.
  def single?
    options.size < 2
  end

  def current
    @current ||= choice_or_fallback(@cookies[cookie].to_s) || default
  end

  def current?(key)
    current == key.to_s
  end

  def default
    offered?(@default) ? @default : keys.first
  end

  def rows?
    current?("rows")
  end

  def table?
    current?("table")
  end

  # The markup of the view in use: "items", "table" or that of a view of its own.
  def current_markup
    options.find { |view| view.key == current }&.markup
  end

  # A view of the module's own is in use, neither the items nor the table.
  def own?
    !%w[items table].include?(current_markup)
  end

  # The classes of the list and of its head: -view-<key>, and -wide for the rows, which the
  # styles of the row view (list_item_row.scss) and older styles ask for.
  def class_names
    ["-view-#{current}", ("-wide" if rows?)].compact
  end

  private

    def choice_or_fallback(choice)
      return choice if offered?(choice)

      fallback = FALLBACKS[choice]
      fallback if fallback && offered?(fallback)
    end

    def build(view)
      if view.is_a?(Hash)
        view = view.symbolize_keys
        key = view.fetch(:key).to_s
        View.new(key: key, icon: view.fetch(:icon), label: view.fetch(:label),
                 markup: (view[:markup].presence || key).to_s)
      else
        key = view.to_s
        standard = STANDARD.fetch(key)
        View.new(key: key, icon: standard[:icon], label: I18n.t("custom.list_views.#{key}"),
                 markup: standard[:markup])
      end
    end
end

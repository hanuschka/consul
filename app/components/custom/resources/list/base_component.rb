# frozen_string_literal: true

class Resources::List::BaseComponent < ApplicationComponent
  DEFAULT_VIEW_COOKIE = "wide_resources"
  VIEW_MODES = %w[list tiles].freeze

  renders_one :toolbar, ->(**options) {
    Resources::List::ToolbarComponent.new(wide: wide?, view_cookie: @view_cookie, **options)
  }
  renders_one :items
  renders_one :footer
  # The button that creates an entry, shown in the empty list that is not filtered.
  renders_one :empty_action

  # empty: what the list shows without entries, as the arguments of
  # Resources::List::EmptyComponent (kind:, filtered:, projekt_phase:). empty_text: is the
  # older call with one bare line.
  def initialize(title: nil, empty_text: nil, empty: nil, view_cookie: DEFAULT_VIEW_COOKIE,
                 wide_by_default: false)
    @title = title
    @empty_text = empty_text
    @empty = empty
    @view_cookie = view_cookie
    @wide_by_default = wide_by_default
  end

  # The view a visitor chose (cookie), until then the default of the page. Also asked by a
  # toolbar that stands on its own above the list.
  def self.wide?(cookies, view_cookie, wide_by_default)
    value = cookies[view_cookie]
    value.present? ? value == "true" : wide_by_default
  end

  def wide?
    self.class.wide?(helpers.cookies, @view_cookie, @wide_by_default)
  end

  def page_specific_view_cookie?
    @view_cookie != DEFAULT_VIEW_COOKIE
  end

  def empty_component
    @empty_component ||=
      if @empty.present?
        Resources::List::EmptyComponent.new(**@empty)
      elsif @empty_text.present?
        Resources::List::EmptyComponent.new(text: @empty_text)
      end
  end

  def class_names
    wide? ? "-wide" : ""
  end
end

# frozen_string_literal: true

class Resources::List::BaseComponent < ApplicationComponent
  DEFAULT_VIEW_COOKIE = Resources::List::Views::DEFAULT_COOKIE

  renders_one :toolbar, ->(**options) {
    Resources::List::ToolbarComponent.new(views: @views, view_cookie: @view_cookie,
                                          default_view: @default_view, **options)
  }
  renders_one :items
  # The table of the entries (Resources::List::TableComponent), shown in place of the items
  # while the table is the view in use. Only the view in use is rendered.
  renders_one :table
  # What a view of the module's own shows (a hash in views:, such as a calendar), in place of
  # the items while that view is in use. The block asks views.current which one it is.
  renders_one :own_view
  renders_one :footer
  # The button that creates an entry, shown in the empty list that is not filtered.
  renders_one :empty_action

  # empty: what the list shows without entries, as the arguments of
  # Resources::List::EmptyComponent (kind:, filtered:, projekt_phase:). empty_text: is the
  # older call with one bare line.
  # views:, default_view:, view_cookie: the views of the list (Resources::List::Views); a
  # toolbar that stands on its own above the list gets the same three.
  def initialize(title: nil, empty_text: nil, empty: nil, views: Resources::List::Views::TILES_AND_ROWS,
                 default_view: nil, view_cookie: DEFAULT_VIEW_COOKIE)
    @title = title
    @empty_text = empty_text
    @empty = empty
    @views = views
    @default_view = default_view
    @view_cookie = view_cookie
  end

  def views
    @views_choice ||= Resources::List::Views.new(helpers.cookies, available: @views,
                                                                  default: @default_view,
                                                                  cookie: @view_cookie)
  end

  def wide?
    views.rows?
  end

  def table_view?
    views.table? && table?
  end

  def own_view_shown?
    views.own? && own_view?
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
    views.class_names.join(" ")
  end

  def data
    { refreshed_label: t("custom.list_refresh.updated", shown: "{shown}"),
      refreshed_count_label: t("custom.list_refresh.updated_with_count", count: "{count}"),
      view_cookie: views.cookie, views: views.keys.join(" ") }
  end
end

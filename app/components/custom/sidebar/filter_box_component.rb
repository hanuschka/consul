# frozen_string_literal: true

# One filter box for every list page (decided 04.12.2026, galerie/seitenleiste):
# each filter is a collapsible group that shows its state on the right while closed.
# The first group and every group with a selection stand open. "Zurücksetzen" is a
# quiet link in the title, shown only while something is selected. On phones the box
# is collapsed like every card and its title reads "Filter (n)".
#
#   render Sidebar::FilterBoxComponent.new do |box|
#     box.with_group(title: "Gebiet", summary: "Alle Gebiete", selected_count: 0,
#                    param_keys: %w[geozone_affiliation]) do
#       ...the filter itself...
#     end
#   end
#
# A group whose block renders nothing (feature off, not signed in) is left out, and a
# box without groups is not rendered at all.
#
# Inside a phase tab of a project page only the tab is reloaded. There the box gets both
# addresses of the current list: remote_url (the tab) and push_url (the whole page, for
# the address bar), see url_to_footer_tab.
class Sidebar::FilterBoxComponent < ApplicationComponent
  renders_many :groups, "Sidebar::FilterBoxGroupComponent"
  # A line above the groups that is no filter, e.g. the way to the archive of the Vorhabenliste.
  renders_one :lead

  def initialize(remote_url: nil, push_url: nil)
    @remote_url = remote_url.presence
    @push_url = push_url.presence
  end

  def before_render
    rendered_groups
  end

  def render?
    rendered_groups.any?
  end

  private

    # [[group, html], ...] of the groups that have content. Rendered once, up front,
    # because the title needs their count and the first visible group stands open.
    # Trailing groups come last, in the order the view names them.
    def rendered_groups
      @rendered_groups ||= begin
        first = true

        groups.partition { |group| !group.trailing? }.flatten.filter_map do |group|
          group.first = first
          html = group.to_s
          next if html.blank?

          first = false
          [group, html]
        end
      end
    end

    def selected_count
      rendered_groups.sum { |group, _| group.selected_count }
    end

    def title_suffix
      "(#{selected_count})" if selected_count.positive?
    end

    def remote?
      @remote_url.present? && @push_url.present?
    end

    def remote_data
      remote? ? { remote_url: @remote_url, push_url: @push_url } : {}
    end

    # The current list without any filter of this box; sorting, search and view stay.
    def reset_path
      without_filters(@push_url || request.fullpath)
    end

    def reset_data
      remote? ? { remote_url: without_filters(@remote_url), push_url: reset_path } : {}
    end

    def without_filters(address)
      filter_keys = rendered_groups.flat_map { |group, _| group.param_keys }.map(&:to_s)
      uri = URI.parse(address)
      query = Rack::Utils.parse_nested_query(uri.query).except(*filter_keys, "page")
      uri.query = query.to_query.presence

      uri.to_s
    end
end

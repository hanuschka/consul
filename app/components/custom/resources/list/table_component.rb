# frozen_string_literal: true

# The table view of a list (decided 06.12.2026, galerie/listen-ansichten, look A): one calm
# card, quiet column heads, the title in the colour of the text as the link, numbers on the
# right, a state as a coloured dot with its word, a small button in the last column. On a
# phone every entry becomes two lines: the title with one value on the right, below a short
# line of facts and the button. One markup for both, the styles change the layout
# (resources_table.scss), so every button exists once on the page.
#
# A module inherits from this class and says
#   columns              which columns, in order (column(...)); the first is :title
#   title(resource)      and url(resource): the link of the row
#   cell_<key>(resource) what a cell holds
# and may say title_note(resource) (a note behind the title) and title_link_options(resource).
#
# A column:
#   key      :title, :action (the button, its head is read out only) or a key of its own
#   label    the head
#   numeric: on the right with digits of equal width
#   order:   the order of the list this column sorts by, a link only where the list offers
#            it (orders:); direction: :ascending for a title, else :descending. A column that
#            sorts both ways gives a hash: { ascending:, descending:, first: }.
#   phone:   :value (right of the title), :meta (the line below, up to two, in order)
#
# The button of a row is the component the tile renders (the support, the ballot): the
# answers of the server find it by its id, as only one view of the list is on the page.
# The count next to it follows: a module names the columns a support changes (live_columns),
# their cells carry an id (cell_id), and the answer draws such a cell again with only:.
class Resources::List::TableComponent < ApplicationComponent
  Column = Struct.new(:key, :label, :numeric, :order, :direction, :phone, keyword_init: true)
  TONES = { green: "#1a7f37", orange: "#c77700", red: "#c0261c", grey: "#6b7280" }.freeze
  TOPICS_SHOWN = 2

  # What stands above the table, such as a legend.
  renders_one :above

  attr_reader :resources

  # orders:, current_order:, param:, remote_url:, in_projekt_footer_tab: as the toolbar of the
  # list gets them, so a column head sorts as the sort field of the toolbar does.
  # only: a column key; the table is then just the content of that cell of the first resource,
  # for the answer of a support.
  def initialize(resources:, caption: nil, orders: [], current_order: nil, param: "order", remote_url: nil,
                 in_projekt_footer_tab: false, only: nil)
    @resources = resources
    @only = only
    @caption = caption
    @orders = Array(orders).map(&:to_s)
    @current_order = current_order.to_s
    @param = param
    @remote_url = remote_url
    @in_projekt_footer_tab = in_projekt_footer_tab
  end

  def render?
    resources.present?
  end

  def columns
    raise NotImplementedError
  end

  # What the table is called for screen readers; a module names its entries.
  def caption
    @caption.presence || default_caption
  end

  def default_caption
    t("custom.list_views.table")
  end

  def title(resource)
    raise NotImplementedError
  end

  def url(resource)
    raise NotImplementedError
  end

  def title_note(_resource)
    nil
  end

  # What a module itself puts at the head of its table card, above the column heads, such as
  # the legend of its symbols.
  def legend
    nil
  end

  # The columns whose cells a support changes; their cells carry an id.
  def live_columns
    []
  end

  def self.cell_id(resource, key)
    "#{ActionView::RecordIdentifier.dom_id(resource)}_#{key}_cell"
  end

  def cell_id(resource, column)
    self.class.cell_id(resource, column.key) if live_columns.include?(column.key)
  end

  def only_cell
    cell(resources.first, Column.new(key: @only))
  end

  # More options of the title link, such as data: or target:.
  def title_link_options(_resource)
    {}
  end

  def cell(resource, column)
    public_send(:"cell_#{column.key}", resource)
  end

  def caption_id
    @caption_id ||= "resources-table-caption-#{SecureRandom.hex(4)}"
  end

  def cell_classes(column)
    classes = ["resources-table--cell", "-#{column.key.to_s.dasherize}"]
    classes << "-numeric" if column.numeric
    classes << "-sorted" if sorted?(column)
    # One class: the styles of the support reach the button with it, without growing stronger
    # in the tiles (list_item_support.scss).
    classes << "resources-table--action" if column.key == :action
    classes.concat(phone_classes(column))
    classes
  end

  def head_classes(column)
    classes = ["resources-table--head", "-#{column.key.to_s.dasherize}"]
    classes << "-numeric" if column.numeric
    classes << "-sorted" if sorted?(column)
    classes
  end

  def head_label(column)
    return column.label unless column.key == :action

    tag.span(column.label.presence || t("custom.list_views.table_action"), class: "show-for-sr")
  end

  def sortable?(column)
    column_orders(column).values.any? { |order| @orders.include?(order) }
  end

  def sort_direction(column)
    column_orders(column).key(@current_order) if sortable?(column)
  end

  def sorted?(column)
    sort_direction(column).present?
  end

  def aria_sort(column)
    sort_direction(column)&.to_s
  end

  def sort_icon(column)
    case sort_direction(column)
    when :ascending then "fa-sort-up"
    when :descending then "fa-sort-down"
    else "fa-sort"
    end
  end

  def sort_link(column, &block)
    order = next_order(column)
    link_to(sort_path(order), class: sort_link_classes, data: sort_link_data(order),
                              title: t("custom.list_views.sort_by", column: column.label), &block)
  end

  # A state as a dot in its colour with its word. color: :green, :orange, :red, :grey or a
  # colour of the backend (the status of a report, the sentiment).
  def status(text, color = :grey)
    return if text.blank?

    dot = TONES.fetch(color.to_s.to_sym, color.to_s.presence || TONES[:grey])
    tag.span(class: "resources-table--status", style: "--dt-dot: #{dot}") do
      safe_join([tag.i(aria: { hidden: true }), text])
    end
  end

  # The first pill of the tile (Resources::PillsComponent) as a dot with its word.
  def pill_status(resource)
    pills = Resources::PillsComponent.new(resource: resource)
    pill = pills.pills.first
    return if pill.nil?

    text = pill.text.presence || t(pill.key, **(pill.options || {}))
    pill.dot || pill.kind == :sentiment ? status(text, pill.color.presence || :grey) : quiet(text)
  end

  # Quiet text, such as a topic or a date.
  def quiet(text)
    return if text.blank?

    tag.span(text, class: "resources-table--quiet")
  end

  # "11 von 10" with a short bar, the reached goal in green.
  def quorum(count, needed)
    reached = count >= needed
    percent = needed.positive? ? [(count * 100.0 / needed).round, 100].min : 100

    tag.span(class: ["resources-table--quorum", ("-reached" if reached)]) do
      safe_join([
        tag.span(t("custom.list_views.quorum", count: helpers.number_with_delimiter(count),
                                               needed: helpers.number_with_delimiter(needed))),
        tag.span(tag.span(style: "width: #{percent}%"), class: "resources-table--bar", aria: { hidden: true })
      ])
    end
  end

  # In favour and against: two counts with their thumbs, the words for screen readers.
  def rating(agree, disagree)
    tag.span(class: "resources-table--rating") do
      safe_join([
        rating_count(agree, "far fa-thumbs-up", "agree", nil),
        rating_count(disagree, "far fa-thumbs-down", "disagree", "-against")
      ])
    end
  end

  # The topics of an entry, quiet: the first two and "+ n".
  def topics(resource)
    return unless resource.try(:labels_available?)

    names = resource.projekt_labels.map(&:name).compact_blank
    return if names.empty?

    text = names.first(TOPICS_SHOWN).join(", ")
    text += " +#{names.size - TOPICS_SHOWN}" if names.size > TOPICS_SHOWN
    quiet(text)
  end

  # What only the phone shows, such as the word behind a number.
  def phone_only(text)
    tag.span(text, class: "resources-table--phone-only")
  end

  private

    def phone_classes(column)
      if column.key == :action
        ["-phone-action"]
      elsif column.phone == :value
        ["-phone-value"]
      elsif column.phone == :meta && meta_columns.include?(column)
        ["-phone-meta", "-phone-meta-#{meta_columns.index(column) + 1}"]
      else
        []
      end
    end

    def meta_columns
      @meta_columns ||= columns.select { |column| column.phone == :meta }.first(2)
    end

    def rating_count(count, icon, side, class_name)
      tag.span(class: class_name) do
        safe_join([
          tag.i(class: icon, aria: { hidden: true }),
          tag.span(helpers.number_with_delimiter(count), aria: { hidden: true }),
          tag.span(t("custom.list_views.#{side}", count: count), class: "show-for-sr")
        ])
      end
    end

    # { ascending: order, descending: order } of a column, the one way it sorts or both.
    def column_orders(column)
      order = column.order
      return {} if order.blank?
      return order.slice(:ascending, :descending).transform_values(&:to_s) if order.is_a?(Hash)

      { (column.direction || :descending) => order.to_s }
    end

    # The first click sorts the way the column starts with, the next the other way.
    def next_order(column)
      orders = column_orders(column)
      first = (column.order.is_a?(Hash) && column.order[:first]) || orders.keys.first
      return orders[first] unless sort_direction(column) == first && orders.size > 1

      orders.except(first).values.first
    end

    # The head is the word of custom.list_views.columns unless a module names its own.
    def column(key, label = nil, **options)
      label ||= t("custom.list_views.columns.#{key}", default: nil) unless key == :action
      Column.new(key: key, label: label, **options)
    end

    def sort_path(order)
      if helpers.params[:projekt_phase_id].present?
        helpers.url_to_footer_tab(**{ @param.to_sym => order, remote: true })
      elsif @remote_url.present?
        "#{@remote_url}?#{@param}=#{order}"
      else
        helpers.current_path_with_query_params(**{ @param.to_sym => order, page: nil })
      end
    end

    # The same as the sort field of the toolbar (Shared::FilterDropdownComponent).
    def sort_link_data(order)
      data = {}

      if @remote_url.present?
        data["nonblock-remote"] = "true"
        data["remote"] = "true"
        data["loader-target"] = @in_projekt_footer_tab ? "#footer-content" : ".main-column"
      end

      if @in_projekt_footer_tab && helpers.params[:projekt_phase_id].present?
        data["footer-tab-back-url"] = helpers.url_to_footer_tab(**{ @param.to_sym => order })
      end

      data
    end

    def sort_link_classes
      classes = ["resources-table--sort"]
      classes << "js-filter-dropdown-link" if @remote_url.present?
      classes << "js-remote-link-push-state" if @remote_url.present? && @in_projekt_footer_tab
      classes
    end
end

# frozen_string_literal: true

# The table of the plan list and its archive, in the look of every table
# (Resources::List::TableComponent): Vorhaben, Datum, Kategorie, Ort and the badges, with the
# legend of the badges above. Title, date, topics and districts sort both ways. On a phone
# the badges stand right of the title, date and topics below.
class MunicipalPlans::TableComponent < Resources::List::TableComponent
  SORTABLE_COLUMNS = {
    title: { ascending: "title", descending: "title_desc", first: :ascending },
    date: { ascending: "content_updated_at_asc", descending: "content_updated_at", first: :descending },
    topics: { ascending: "topics", descending: "topics_desc", first: :ascending },
    districts: { ascending: "districts", descending: "districts_desc", first: :ascending }
  }.freeze
  PARTICIPATION_BADGES = { formal_participation: :formal, informal_participation: :informal }.freeze

  def initialize(municipal_plans:, caption: nil, current_order: nil, orders: nil, **options)
    orders ||= SORTABLE_COLUMNS.values.flat_map { |order| order.slice(:ascending, :descending).values }
    super(resources: municipal_plans, caption: caption, current_order: current_order, orders: orders,
          **options)
  end

  def columns
    @columns ||= [
      column(:title, label_for(:title), order: SORTABLE_COLUMNS[:title]),
      column(:date, label_for(:date), order: SORTABLE_COLUMNS[:date], phone: :meta),
      column(:topics, label_for(:topics), order: SORTABLE_COLUMNS[:topics], phone: :meta),
      column(:districts, label_for(:districts), order: SORTABLE_COLUMNS[:districts]),
      column(:badges, label_for(:badges), phone: :value)
    ]
  end

  def default_caption
    t("custom.municipal_plans.index.table.caption")
  end

  def title(municipal_plan)
    municipal_plan.title
  end

  def url(municipal_plan)
    helpers.municipal_plan_path(municipal_plan)
  end

  # The badges and what they mean, a strip at the head of the card (legende.html, B): the word
  # of the column first, for the eye only, as the list carries the name for screen readers.
  def legend
    tag.div(class: "municipal-plans-table--legend") do
      safe_join([
        tag.span(label_for(:badges), class: "municipal-plans-table--legend-title", aria: { hidden: true }),
        tag.ul(class: "municipal-plans-table--legend-list",
               aria: { label: t("custom.municipal_plans.index.table.legend") }) do
          safe_join(badge_kinds.map { |badge| legend_entry(badge) })
        end
      ])
    end
  end

  def cell_date(municipal_plan)
    return if municipal_plan.content_updated_at.blank?

    quiet(l(municipal_plan.content_updated_at, format: "%d.%m.%Y"))
  end

  def cell_topics(municipal_plan)
    quiet(municipal_plan.sorted_topic_names.join(", "))
  end

  def cell_districts(municipal_plan)
    quiet(municipal_plan.sorted_district_names.join(", "))
  end

  # Each badge a symbol with its word in a tooltip; the participation explains itself there.
  def cell_badges(municipal_plan)
    return if municipal_plan.badges.none?

    tag.ul(class: "municipal-plans-table--badges") do
      safe_join(municipal_plan.badges.map { |badge| tag.li(badge_with_tooltip(badge)) })
    end
  end

  private

    def label_for(key)
      t("custom.municipal_plans.index.table.columns.#{key}")
    end

    def badge_kinds
      MunicipalPlans::BadgesComponent::ICONS.keys
    end

    def badge_label(badge)
      t("custom.municipal_plans.badges.#{badge}")
    end

    def badge_icon(badge)
      icon = MunicipalPlans::BadgesComponent::ICONS.fetch(badge, "circle")
      tag.i(class: "fas fa-#{icon}", aria: { hidden: true })
    end

    def legend_entry(badge)
      kind = PARTICIPATION_BADGES[badge]
      info = (render MunicipalPlans::ParticipationInfoComponent.new(kind: kind) if kind)
      tag.li(safe_join([badge_icon(badge), " ", badge_label(badge), info].compact))
    end

    def badge_with_tooltip(badge)
      badge_tag = tag.span(class: "municipal-plans-table--badge", role: "img", tabindex: 0,
                           aria: { label: badge_label(badge) }) do
        safe_join([badge_icon(badge),
                   tag.span(badge_label(badge), class: "municipal-plans-table--badge-label",
                                                aria: { hidden: true })])
      end

      content_tag("rich-tooltip") do
        safe_join([badge_tag, content_tag("template", tooltip_content(badge))])
      end
    end

    def tooltip_content(badge)
      kind = PARTICIPATION_BADGES[badge]
      return badge_label(badge) unless kind

      tag.span(class: "rich-tooltip-content") do
        safe_join([
          tag.span(badge_label(badge), class: "rich-tooltip-content--title"),
          tag.span(t("custom.municipal_plans.participation_info.#{kind}.text"),
                   class: "rich-tooltip-content--text")
        ])
      end
    end
end

# frozen_string_literal: true

# The table of the ideas: Idee, Kategorie, Laufzeit, Unterstützung (with the goal, where an
# idea has one) and the support button of the tile. On a phone the support stands right of
# the title.
class Ideas::TableComponent < Resources::List::TableComponent
  def columns
    @columns ||= [
      column(:title, t("custom.list_views.columns.idea")),
      (column(:category, t("custom.list_views.columns.category"), phone: :meta) if any_category?),
      column(:runtime, t("custom.list_views.columns.runtime"), phone: :meta),
      column(:support, t("custom.list_views.columns.support"), numeric: true, order: "most_supported",
                                                               phone: :value),
      column(:action)
    ].compact
  end

  def default_caption
    t("custom.list_views.captions.ideas")
  end

  def title(idea)
    idea.title
  end

  def url(idea)
    helpers.idea_path(idea)
  end

  def cell_category(idea)
    quiet(idea.category.name) if idea.category.present?
  end

  # How long a running idea still runs, any other its status: the pill of the tile.
  def cell_runtime(idea)
    pill = Resources::PillsComponent.new(resource: idea).pills.first
    quiet(pill.text.presence || t(pill.key, **(pill.options || {}))) if pill.present?
  end

  def live_columns
    [:support]
  end

  def cell_support(idea)
    needed = idea.votes_needed_for_success.to_i
    return quorum(idea.cached_votes_up, needed) if needed.positive?

    helpers.number_with_delimiter(idea.cached_votes_up)
  end

  # The support of the tile, made small; the answer of a support replaces it by its id.
  def cell_action(idea)
    tag.div(class: "supports-container js-support-holder") do
      render Ideas::VotesComponent.new(idea)
    end
  end

  private

    def any_category?
      resources.any? { |idea| idea.category.present? }
    end
end

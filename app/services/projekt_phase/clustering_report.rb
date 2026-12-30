class ProjektPhase::ClusteringReport
  TYPES = %w[topic semantic].freeze

  Category = Struct.new(:name, :subcategories) do
    # Paragraphs below the heading; these topics have none.
    def notes = []

    def resources_count
      subcategories.sum(&:resources_count)
    end

    def counts_label
      "#{subcategories.size} #{I18n.t("custom.ai_stats.topic_clustering.subcategories")} • " \
        "#{resources_count} #{I18n.t("custom.ai_stats.topic_clustering.resources")}"
    end
  end
  Subcategory = Struct.new(:name, :resources) do
    def resources_count
      resources.size
    end
  end
  Resource = Struct.new(:id, :title, :url, :author_name, :author_url) do
    def quote = nil
  end

  attr_reader :projekt_phase, :clustering_type

  def self.resource_url(resource, **url_options)
    url_helpers = Rails.application.routes.url_helpers

    case resource
    when Budget::Investment
      url_helpers.budget_investment_url(resource.budget, resource, **url_options)
    when Comment
      comment_url(resource, url_helpers, url_options)
    else
      url_helpers.proposal_url(resource, **url_options)
    end
  end

  def self.comment_url(comment, url_helpers, url_options)
    commentable = comment.commentable
    anchor = "comment_#{comment.id}"

    case commentable
    when Proposal
      url_helpers.proposal_url(commentable, anchor: anchor, **url_options)
    when Budget::Investment
      url_helpers.budget_investment_url(commentable.budget, commentable, anchor: anchor, **url_options)
    end
  end
  private_class_method :comment_url

  def initialize(projekt_phase, clustering_type)
    @projekt_phase = projekt_phase
    @clustering_type = clustering_type
  end

  def title
    heading = I18n.t("custom.ai_stats.clustering_export.pdf_title_#{clustering_type}")

    "#{heading} - #{projekt_phase.projekt.title}"
  end

  def filename(extension)
    [
      projekt_phase.projekt.title.parameterize,
      projekt_phase.title.parameterize,
      "#{clustering_type}-clustering"
    ].compact_blank.join("-") + ".#{extension}"
  end

  def categories
    @categories ||= raw_categories.map do |category|
      Category.new(category["name"].to_s, subcategories_for(category))
    end
  end

  # The figures at the top of the documents as [number, label].
  def summary
    [
      [topics_count, I18n.t("custom.ai_stats.topic_clustering.category_groups")],
      [resources_count, I18n.t("custom.ai_stats.topic_clustering.resources")]
    ]
  end

  # The topics the AI found, without the group of contributions it left out.
  def topics_count
    raw_categories.count { !it["unassigned"] }
  end

  def resources_count
    categories.sum(&:resources_count)
  end

  private

    def raw_categories
      clustering = projekt_phase.projekt_phase_evaluation&.data&.dig("ai_stats", "#{clustering_type}_clustering")

      case clustering
      when Array
        clustering
      when Hash
        clustering["categories"] || clustering.values
      else
        []
      end
    end

    def subcategories_for(category)
      (category["subtopics"] || category["subcategories"] || []).map do |subcategory|
        resources = resources_by_id.values_at(*resource_ids(subcategory)).compact

        Subcategory.new(subcategory["name"].to_s, resources)
      end
    end

    def resource_ids(subcategory)
      Array(subcategory["resource_ids"] || subcategory["proposal_ids"]).map(&:to_i).uniq
    end

    def resources_by_id
      @resources_by_id ||= begin
        ids = raw_categories.flat_map { |category| all_resource_ids(category) }
        records = resource_scope.where(id: ids).to_a
        preload_comment_budgets(records)

        records.to_h { [it.id, resource_entry(it)] }
      end
    end

    def all_resource_ids(category)
      (category["subtopics"] || category["subcategories"] || []).flat_map { resource_ids(it) }
    end

    def resource_scope
      scope = AiAnalytics::ClusteringCore.resources_scope(projekt_phase)

      if scope.klass == Comment
        scope.includes(:user, :translations, :commentable)
      elsif scope.klass == Budget::Investment
        scope.includes(:translations, :budget, :author)
      else
        scope.includes(:translations, :author)
      end
    end

    def preload_comment_budgets(records)
      investments = records.grep(Comment).filter_map(&:commentable).grep(Budget::Investment)
      return if investments.empty?

      ActiveRecord::Associations::Preloader.new(records: investments, associations: :budget).call
    end

    def resource_entry(resource)
      author = resource.author

      Resource.new(
        resource.id,
        resource_title(resource),
        self.class.resource_url(resource, **UrlOptions.default),
        author&.username,
        author && Rails.application.routes.url_helpers.user_url(author, **UrlOptions.default)
      )
    end

    def resource_title(resource)
      if resource.is_a?(Comment)
        ActionView::Base.full_sanitizer.sanitize(resource.body.to_s).squish.truncate(140)
      else
        resource.title
      end
    end
end

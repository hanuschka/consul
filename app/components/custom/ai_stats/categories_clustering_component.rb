class AiStats::CategoriesClusteringComponent < ApplicationComponent
  TOPIC_COLORS = %w[#D4A017 #4A7C2F #2E6B8A #7B4B94 #C75B39 #3D7A6B #8B5A2B #5C6BC0].freeze

  renders_one :header_actions
  renders_one :note
  renders_one :bottom_content

  def initialize(clustering_data:, title_key:, projekt_phase_id:)
    @clustering_data = clustering_data || {}
    @title_key = title_key
    @projekt_phase_id = projekt_phase_id
  end

  def title_key
    @title_key
  end

  def cluster_modifier_class
    case @title_key
    when "custom.ai_stats.topic_clustering"
      "ai-clustering--topic"
    when "custom.ai_stats.semantic_clustering"
      "ai-clustering--semantic"
    end
  end

  def categories
    return @clustering_data if @clustering_data.is_a?(Array)

    @clustering_data.values
  end

  def render?
    categories.any?
  end

  def total_resources_count
    categories.sum { |c| resource_count(c) }
  end

  def total_categories_count
    categories.count { !it["unassigned"] }
  end

  def category_color(index)
    TOPIC_COLORS[index % TOPIC_COLORS.length]
  end

  def subcategory_count(category)
    category["subtopics"]&.size || 0
  end

  def resource_count(category)
    # binding.pry
    (category["subtopics"] || []).sum { subcategory_resource_count(it) }
  end

  def subcategory_resource_count(subcategory)
    resources_for_subcategory(subcategory).size
  end

  def resources_for_subcategory(subcategory)
    resources_by_id.values_at(*subcategory_resource_ids(subcategory)).compact
  end

  def resource_image_url(resource)
    return nil unless resource.image&.attached?

    resource.image.variant(:thumb2)
  end

  def resource_path(resource)
    ProjektPhase::ClusteringReport.resource_url(resource, only_path: true) || "#"
  end

  def resource_has_image?(resource)
    return false if resource.is_a?(Comment)

    resource.image&.attached?
  end

  def resource_title(resource)
    return resource.body.to_s.truncate(140) if resource.is_a?(Comment)

    resource.title
  end

  def resource_labels(resource)
    return [] if resource.is_a?(Comment)

    resource.projekt_labels
  end

  def resource_sentiment(resource)
    return nil if resource.is_a?(Comment)

    resource.sentiment
  end

  private

    def resources_by_id
      @resources_by_id ||= load_resources.index_by(&:id)
    end

    def load_resources
      resource_ids = categories.flat_map do |category|
        (category["subtopics"] || []).flat_map { subcategory_resource_ids(it) }
      end
      return [] if resource_ids.empty?

      resources = resource_scope.where(id: resource_ids).to_a
      preload_commentable_budgets(resources)

      resources
    end

    def subcategory_resource_ids(subcategory)
      Array(subcategory["resource_ids"] || subcategory["proposal_ids"]).map(&:to_i).uniq
    end

    def phase_resources
      projekt_phase = ProjektPhase.find_by(id: @projekt_phase_id)
      return Proposal.none if projekt_phase.nil?

      AiAnalytics::ClusteringCore.resources_scope(projekt_phase)
    end

    def resource_scope
      query = phase_resources

      if query.klass == Comment
        query.includes(:user, :translations, :commentable)
      elsif query.klass == Budget::Investment
        query.includes(
          :translations,
          :budget,
          image: { attachment_attachment: :blob },
          projekt_labels: :translations,
          sentiment: :translations
        )
      else
        query.includes(
          :translations,
          image: { attachment_attachment: :blob },
          projekt_labels: :translations,
          sentiment: :translations
        )
      end
    end

    def preload_commentable_budgets(resources)
      investments = resources.grep(Comment).filter_map(&:commentable).grep(Budget::Investment)
      return if investments.empty?

      ActiveRecord::Associations::Preloader.new(records: investments, associations: :budget).call
    end
end

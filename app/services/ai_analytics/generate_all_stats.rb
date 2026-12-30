# Everything the AI writes about one phase, as stored in its ai_stats.
#
# "analysis_notes" tells the admin page what the reader should know about this
# run: "failed" names the groupings that could not be generated (their previous
# version is kept), "shortened" and "shortened_comments" say how many texts had
# to be cut and to how many characters.
class AiAnalytics::GenerateAllStats < ApplicationService
  attr_reader :projekt_phase

  def initialize(projekt_phase)
    @projekt_phase = projekt_phase
  end

  def call
    resources = get_resources

    if resources.empty?
      Rails.logger.info("[AI Analytics] GenerateAllStats: No resources found for projekt_phase ##{projekt_phase.id}")
      return {}
    end

    Rails.logger.info("[AI Analytics] GenerateAllStats: Starting analysis for #{resources.count} resources (projekt_phase ##{projekt_phase.id})")

    summary_stats = AiAnalytics::ProjektPhaseSummary.call(projekt_phase)

    result = {
      summary: summary_stats[:summary],
      tone_of_participation: summary_stats[:tone_of_participation]
    }

    result[:tone_of_comments] = summary_stats[:tone_of_comments]
    result[:topic_clustering] = current_or_previous("topic_clustering", generate_topic_clustering)
    result[:semantic_clustering] = current_or_previous("semantic_clustering", generate_semantic_clustering)

    notes = {
      failed: failed.presence,
      shortened: AiAnalytics::ClusteringCore.contribution_texts(resources).shortening,
      shortened_comments: summary_stats[:shortened_comments]
    }.compact
    result[:analysis_notes] = notes if notes.any?

    result.tap do
      Rails.logger.info("[AI Analytics] GenerateAllStats: Successfully completed analysis for projekt_phase ##{projekt_phase.id}")
    end
  end

  private

    def failed
      @failed ||= []
    end

    def current_or_previous(key, topics)
      return topics unless topics.nil?

      failed << key
      projekt_phase.ai_stats&.dig(key) || []
    end

    def get_resources
      case projekt_phase
      when ProjektPhase::ProposalPhase
        projekt_phase.resources.base_selection.includes(:author, comments: :user)
      when ProjektPhase::BudgetPhase
        return [] unless projekt_phase.budget

        projekt_phase.budget.investments.includes(:author, comments: :user)
      when ProjektPhase::CommentPhase
        projekt_phase.comments.includes(:user)
      else
        []
      end
    end

    def generate_topic_clustering
      AiAnalytics::TopicClustering.call(projekt_phase)
    end

    def generate_semantic_clustering
      AiAnalytics::SemanticClustering.call(projekt_phase)
    end
end

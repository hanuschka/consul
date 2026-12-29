class AiAnalytics::ClusteringCore
  class << self
    def target_language
      Rails.env.development? ? "English" : "German"
    end

    def resource_type_name(resources)
      return "items" if resources.empty?

      if resources.first.is_a?(Budget::Investment)
        "investments"
      elsif resources.first.is_a?(Comment)
        "comments"
      else
        "proposals"
      end
    end

    def get_resources(projekt_phase)
      resources_scope(projekt_phase).to_a
    end

    def resources_scope(projekt_phase)
      case projekt_phase
      when ProjektPhase::ProposalPhase
        projekt_phase.proposals.base_selection
      when ProjektPhase::BudgetPhase
        projekt_phase.budget&.investments || Budget::Investment.none
      when ProjektPhase::CommentPhase
        projekt_phase.comments
      else
        Proposal.none
      end
    end

    # What the citizen wrote: the body of a comment, the description of a
    # proposal or an investment.
    def raw_text(resource)
      resource.is_a?(Comment) ? resource.body : resource.description
    end

    def contribution_texts(resources)
      AiAnalytics::ContributionTexts.new(resources.map { raw_text(it) })
    end

    def prepare_resources_data(resources)
      texts = contribution_texts(resources)

      resources.map do |resource|
        text = texts[raw_text(resource)]

        if resource.is_a?(Comment)
          { id: resource.id, content: text }
        else
          { id: resource.id, title: resource.title, description: text }
        end
      end.join("\n\n")
    end

    # The topics of the model's answer, checked against the contributions that
    # were sent: unknown ids go, a contribution counts where it is named first,
    # and what the model left out is listed in a last topic marked "unassigned".
    # Raises when the answer assigns nothing at all.
    def checked_topics(content, resources)
      open_ids = resources.to_set(&:id)
      topics = content.is_a?(Hash) ? Array(content["topics"]) : []
      topics = topics.filter_map { checked_topic(it, open_ids) }

      raise ArgumentError, "the answer assigns no contribution to a topic" if topics.empty?

      open_ids.empty? ? topics : topics + [unassigned_topic(open_ids)]
    end

    def output_schema
      {
        type: "object",
        properties: {
          topics: {
            type: "array",
            items: {
              type: "object",
              properties: {
                name: { type: "string" },
                subtopics: {
                  type: "array",
                  items: {
                    type: "object",
                    properties: {
                      name: { type: "string" },
                      resource_ids: {
                        type: "array",
                        items: { type: "integer" }
                      }
                    },
                    required: ["name", "resource_ids"],
                    additionalProperties: false
                  }
                }
              },
              required: ["name", "subtopics"],
              additionalProperties: false
            }
          }
        },
        required: ["topics"],
        additionalProperties: false
      }
    end

    private

      # Takes the ids it accepts out of open_ids.
      def checked_topic(topic, open_ids)
        subtopics = Array(topic["subtopics"]).filter_map do |subtopic|
          ids = Array(subtopic["resource_ids"]).map(&:to_i).select { open_ids.delete?(it) }

          { "name" => subtopic["name"], "resource_ids" => ids } if ids.any?
        end

        { "name" => topic["name"], "subtopics" => subtopics } if subtopics.any?
      end

      def unassigned_topic(ids)
        name = I18n.t("custom.ai_stats.topic_clustering.unassigned", locale: I18n.default_locale)

        {
          "name" => name,
          "unassigned" => true,
          "subtopics" => [{ "name" => name, "resource_ids" => ids.to_a }]
        }
      end
  end
end

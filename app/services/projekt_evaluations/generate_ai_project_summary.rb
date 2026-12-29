class ProjektEvaluations::GenerateAiProjectSummary < ApplicationService
  DESCRIPTION_TRUNCATE = 500
  MITMACHBOX_PHASE_TYPE = "ProjektPhase::MitmachboxPhase".freeze
  MITMACHBOX_NOTE = "These are anonymous survey answers, not registered participants, " \
                    "even where the overall statistics count them as participants.".freeze

  def initialize(projekt, stats)
    @projekt = projekt
    @stats = stats
  end

  # nil without a model call when the project has no participants,
  # contributions or supports at all.
  def call
    return if no_data?

    get_ai_response(build_user_prompt)
  rescue StandardError => e
    Rails.logger.error("[Evaluation] GenerateAiProjectSummary failed: #{e.class.name}")
    nil
  end

  private

    def target_language
      Rails.env.development? ? "English" : "German"
    end

    def system_instructions
      <<~TEXT
        You are summarizing a citizen participation project for an internal
        evaluation report.

        Write 3 to 5 sentences of plain prose in #{target_language}, covering the goals of the
        project, how broadly citizens took part and the most important results.
        Output plain text only: no HTML, no markdown, no bullet points, no headings.
      TEXT
    end

    def get_ai_response(user_prompt)
      response = Ai::RubyLlmFactory
        .chat(feature: "projekt_evaluations.ai_project_summary")
        .with_instructions(Ai::EvaluationContext.prepend_to(system_instructions, @projekt))
        .ask(user_prompt)

      response.content.to_s.strip.presence
    end

    def build_user_prompt
      <<~TEXT
        Project name: #{@projekt.name}
        Description: #{@projekt.description.to_s.truncate(DESCRIPTION_TRUNCATE)}
        Duration: #{@projekt.total_duration_start} to #{@projekt.total_duration_end}

        Overall statistics:
        - #{totals[:total_participants]} participants
        - #{totals[:total_contributions]} contributions
        - #{totals[:total_supports]} supports
        - #{totals[:phases_count]} participation phases

        Phases:
        #{phases_summary}
      TEXT
    end

    def totals
      @stats[:totals] || {}
    end

    def no_data?
      totals.values_at(:total_participants, :total_contributions, :total_supports).all? { |value| value.to_i.zero? }
    end

    def phases_summary
      (@stats[:phases] || []).filter_map do |phase|
        stats = phase[:stats] || {}
        figures =
          if phase[:phase_type] == MITMACHBOX_PHASE_TYPE
            format_mitmachbox_stats(stats)
          else
            format_phase_stats(stats)
          end
        next if figures.nil?

        "- #{phase[:phase_title]} (#{phase[:phase_type].to_s.demodulize}): #{figures}"
      end.join("\n")
    end

    # Numbers only, read from the whitelisted facts of the Mitmachbox material
    # (its place count is the one of Mitmachbox locations, "Online" is none).
    # A phase without answers, or with stats in an unknown shape, adds no line.
    def format_mitmachbox_stats(stats)
      facts = Mitmachbox::EvaluationAiMaterial.new(stats, projekt_phase: nil).to_h
      return if facts.blank?

      parts = ["#{facts['antworten_gesamt']} Antworten"]
      parts << "#{facts['antworten_mitmachbox']} an der Mitmachbox, #{facts['antworten_online']} online"
      parts << "#{facts['erhebungsorte_anzahl']} Orte" if facts["erhebungsorte_anzahl"]
      parts << "#{facts['tage_mit_antworten']} Tage mit Antworten"
      parts << "#{facts['fragen_anzahl']} Fragen"
      parts << "#{Array(facts['sprachen']).size} Sprachen"

      "#{parts.join(', ')}. #{MITMACHBOX_NOTE}"
    end

    def format_phase_stats(stats)
      parts = []
      parts << "#{stats[:proposals_count]} proposals" if stats[:proposals_count]
      parts << "#{stats[:investments_count]} investments" if stats[:investments_count]
      parts << "#{stats[:participants_count]} participants" if stats[:participants_count]
      parts << "#{stats[:comments_count]} comments" if stats[:comments_count]
      parts << "#{stats[:supports_count]} supports" if stats[:supports_count]

      parts.join(", ")
    end
end

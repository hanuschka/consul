class Ai::Tools::ProjektTemplates::ReadTemplate < Ai::Tools::ProjektTemplates::EditorTool
  ALL_BLOCKS = "content_blocks".freeze

  description "Returns the current texts of one part of the project with their ids, and " \
              "its dates. Section is \"projekt\" (title and subtitle), the id of a phase, " \
              "\"content_blocks\" for the whole project page or \"block.3\" for one block of it. " \
              "Call it before you change a text."

  parameters(
    type: "object",
    properties: {
      section: { type: "string", description: "projekt, a phase id, content_blocks or block.<number>" }
    },
    required: %w[section],
    additionalProperties: false
  )

  def execute(section:)
    draft = editor.draft
    ids = draft.template_texts.all.keys.select { |id| in_section?(id, section) }
    return { error: "Unknown section. Available: #{sections(draft).join(", ")}" } if ids.empty?

    {
      section: section,
      texts: ids.reject { |id| part_removed?(draft, id) }.index_with { |id| draft.text(id) },
      removed: draft.removed_questions.select { |id| in_section?(id, section) },
      dates: dates(draft, section)
    }.compact_blank
  end

  private

    def in_section?(id, section)
      return id.start_with?("block.") if section == ALL_BLOCKS

      ::ProjektTemplate::Texts.section_of(id) == section
    end

    def part_removed?(draft, id)
      draft.removed_questions.any? { |removed| id == removed || id.start_with?("#{removed}.") }
    end

    def sections(draft)
      ["projekt", *draft.phases.pluck("key"), ALL_BLOCKS]
    end

    def dates(draft, section)
      phase = draft.phases.find { |candidate| candidate["key"] == section }
      return if phase.blank?

      period = draft.schedule.phase_period(section)
      result = {}
      result[section] = { start_date: period.begin.iso8601, end_date: period.end.iso8601 } if period

      phase.dig("budget", "stages").to_a.each_index do |index|
        stage = draft.schedule.stage_period(section, index + 1)
        result["#{section}.#{index + 1}"] = {
          start_date: stage.begin.iso8601, end_date: stage.end.iso8601
        }
      end
      phase["events"].to_a.each_index do |index|
        starts_at, ends_at = draft.schedule.event_period(section, index + 1)
        result["#{section}.#{index + 1}"] = {
          start_date: starts_at.to_date.iso8601,
          start_time: starts_at.strftime("%H:%M"),
          end_time: ends_at.strftime("%H:%M")
        }
      end
      phase["milestones"].to_a.each_index do |index|
        result["#{section}.#{index + 1}"] = {
          start_date: draft.schedule.milestone_date(section, index + 1).iso8601
        }
      end

      result
    end
end

class Ai::Tools::ProjektTemplates::UpdateTemplateDates < Ai::Tools::ProjektTemplates::EditorTool
  description "Sets the dates of one phase, event, milestone or budget stage, by the id " \
              "read_template lists under dates. A phase has start_date and end_date, an event " \
              "start_date and start_time, a milestone only start_date. A budget stage has only " \
              "start_date too: it ends when the next stage starts. Send null for what stays."

  parameters(
    type: "object",
    properties: {
      id: { type: "string" },
      start_date: { type: %w[string null], description: "YYYY-MM-DD" },
      end_date: { type: %w[string null], description: "YYYY-MM-DD, phases only" },
      start_time: { type: %w[string null], description: "HH:MM, events only" }
    },
    required: %w[id start_date end_date start_time],
    additionalProperties: false
  )

  def execute(id:, start_date: nil, end_date: nil, start_time: nil)
    changed do
      editor.update_dates(id, start_date: start_date, end_date: end_date, start_time: start_time)
    end
  end
end

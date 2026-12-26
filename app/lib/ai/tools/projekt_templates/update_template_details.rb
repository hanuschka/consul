class Ai::Tools::ProjektTemplates::UpdateTemplateDetails < Ai::Tools::ProjektTemplates::EditorTool
  description "Changes the period of the whole project and fills placeholders everywhere they " \
              "occur. Send null for a date that stays. Name a placeholder as listed in " \
              "open_places or placeholders, without brackets; an empty value opens it again. " \
              "A new period moves all phases along with it; dates set by hand that lie " \
              "outside of it are calculated again and listed in the answer."

  parameters(
    type: "object",
    properties: {
      starts_on: { type: %w[string null], description: "YYYY-MM-DD" },
      ends_on: { type: %w[string null], description: "YYYY-MM-DD" },
      placeholders: {
        type: "array",
        items: {
          type: "object",
          properties: { name: { type: "string" }, value: { type: "string" }},
          required: %w[name value],
          additionalProperties: false
        }
      }
    },
    required: %w[starts_on ends_on placeholders],
    additionalProperties: false
  )

  def execute(starts_on: nil, ends_on: nil, placeholders: [])
    values = Array(placeholders).to_h { |entry| entry.stringify_keys.values_at("name", "value") }

    dates_before = editor.draft.state["dates"].keys

    result = changed do
      editor.update_details(
        starts_on: starts_on.presence, ends_on: ends_on.presence, placeholders: values
      )
    end

    result.merge(dates_calculated_again: dates_before - editor.draft.state["dates"].keys).compact_blank
  end
end

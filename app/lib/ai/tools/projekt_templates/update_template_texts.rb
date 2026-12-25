class Ai::Tools::ProjektTemplates::UpdateTemplateTexts < Ai::Tools::ProjektTemplates::EditorTool
  description "Replaces texts of the project. Each entry names the id from read_template and " \
              "the complete new text, plain text without HTML or markdown. Send only the " \
              "texts that change, all of them in one call."

  parameters(
    type: "object",
    properties: {
      changes: {
        type: "array",
        items: {
          type: "object",
          properties: { id: { type: "string" }, text: { type: "string" }},
          required: %w[id text],
          additionalProperties: false
        }
      }
    },
    required: %w[changes],
    additionalProperties: false
  )

  def execute(changes:)
    texts = changes.to_h { |change| change.stringify_keys.values_at("id", "text") }

    changed { editor.update_texts(texts) }
  end
end

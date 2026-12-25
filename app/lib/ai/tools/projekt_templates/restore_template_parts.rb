class Ai::Tools::ProjektTemplates::RestoreTemplateParts < Ai::Tools::ProjektTemplates::EditorTool
  description "Takes parts back into the project that remove_template_parts left out."

  parameters(
    type: "object",
    properties: { ids: { type: "array", items: { type: "string" }}},
    required: %w[ids],
    additionalProperties: false
  )

  def execute(ids:)
    changed { editor.restore(ids) }
  end
end

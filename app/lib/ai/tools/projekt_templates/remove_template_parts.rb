class Ai::Tools::ProjektTemplates::RemoveTemplateParts < Ai::Tools::ProjektTemplates::EditorTool
  description "Leaves parts out of the project: a phase (survey), a survey question (survey.q5) or " \
              "one answer or statement of a question (survey.q1.a3, survey.q9.i2). Buttons and " \
              "sentences about a removed phase disappear with it. Only call it when the user " \
              "asked for it. restore_template_parts takes it back."

  parameters(
    type: "object",
    properties: { ids: { type: "array", items: { type: "string" }}},
    required: %w[ids],
    additionalProperties: false
  )

  def execute(ids:)
    changed { editor.remove(ids) }
  end
end

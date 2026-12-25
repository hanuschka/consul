# Shared base for the tools that refine a projekt template in the chat. What the
# editor refuses goes back to the model as an answer, so it can correct itself
# or explain it to the admin.
class Ai::Tools::ProjektTemplates::EditorTool < Ai::Tools::ProjektImports::EditorTool
  private

    def changed
      draft = yield

      { status: "updated", open_places: draft.open_placeholders, notice: draft.too_short_notice }.compact
    rescue ::ProjektTemplates::DraftEditor::EditError => e
      { error: "Nothing was saved. #{e.message}" }
    end
end

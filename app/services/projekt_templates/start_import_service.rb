# Turns the answers of the setup form into a draft the admin can refine. The
# chat is always opened with it, also where the AI is switched off: whether the
# admin gets the chat or the plain review step is decided on every visit.
class ProjektTemplates::StartImportService < ApplicationService
  def initialize(user:, form:)
    @user = user
    @form = form
  end

  def call
    projekt_import = ProjektImport.transaction do
      user.projekt_imports.create!(
        source_kind: "template",
        status: "chatting",
        title_image_mode: "none",
        content_locale: form.template.locale,
        source_overlay: form.state.merge("template_key" => form.template.key)
      ).tap { |import| attach_template(import) }
    end
    open_chat(projekt_import)

    ServiceResult.success(projekt_import: projekt_import)
  end

  private

    attr_reader :user, :form

    def attach_template(projekt_import)
      projekt_import.source_bundle.attach(
        io: StringIO.new(form.template.snapshot.to_json),
        filename: "projekt_template_#{form.template.key}.json",
        content_type: "application/json"
      )
    end

    def open_chat(projekt_import)
      AiChat.create!(resource: projekt_import).ai_chat_messages.create!(
        role: "assistant",
        status: "completed",
        content: ProjektTemplates::BuildStartMessage.call(draft: projekt_import.template_draft)
      )
    end
end

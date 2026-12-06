class Projekts::ContentStartSectionComponent < ApplicationComponent
  Option = Struct.new(:key, :modifier, :trigger, :icon)
  Way = Struct.new(:key, :modifier, :icon, :options)

  def initialize(projekt)
    @projekt = projekt
  end

  def render?
    @projekt.present?
  end

  def ai_disabled?
    !Ai::Settings.ai_available?
  end

  # The four options are two ways to the first content: let the AI build the page or
  # build it block by block.
  def ways
    [
      Way.new("ai_way", "-ai", nil, [
        Option.new("file_import_button", "-file-import", "js-projekt-file-import-trigger", "fa-file-upload"),
        Option.new("prompt_button", "-prompt", "js-projekt-prompt-trigger", "fa-pen")
      ]),
      Way.new("own_way", "-own", "fa-layer-group", [
        Option.new("template_button", "-template", "js-projekt-template-trigger", "fa-th-large"),
        Option.new("empty_block_button", "-empty-block", "js-projekt-empty-block-trigger", "fa-plus")
      ])
    ]
  end

  def needs_ai?(way)
    way.key == "ai_way"
  end

  # The same limit as maxFileSize in studio/Projekt/AiFileImport.js.
  def max_file_size_mb
    500
  end

  # Ready sentences for the hints to the AI: a click writes the sentence into the field.
  def suggestions
    Array(t("custom.projekts.content_start_section.file_import_preview.suggestions", default: []))
  end

  def start_text(key)
    t("custom.projekts.content_start_section.#{key}")
  end
end

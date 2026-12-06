require "rails_helper"

describe Projekts::ContentStartSectionComponent do
  let(:projekt) { create(:projekt) }
  let(:ai_way) { page.find(".projekt-content-start-way.-ai") }
  let(:own_way) { page.find(".projekt-content-start-way.-own") }

  def start_text(key)
    I18n.t("custom.projekts.content_start_section.#{key}")
  end

  def have_option(trigger, key)
    have_css("button.#{trigger}", text: start_text("#{key}.button_title"))
  end

  before { allow(Ai::Settings).to receive(:ai_available?).and_return(true) }

  it "is not rendered without a projekt" do
    render_inline Projekts::ContentStartSectionComponent.new(nil)

    expect(page).to have_no_css(".js-content-start-section", visible: :all)
  end

  it "says that visitors do not see the start section" do
    render_inline Projekts::ContentStartSectionComponent.new(projekt)

    expect(page).to have_css("section.js-content-start-section.js-studio-hide-on-preview")
    expect(page).to have_css("h2.projekt-content-start-section--title", exact_text: start_text("title"))
    expect(page).to have_css(".js-content-start-section--title", text: start_text("visitors_note"))
  end

  it "groups the four options into the way with AI and the own way" do
    render_inline Projekts::ContentStartSectionComponent.new(projekt)

    expect(ai_way).to have_css("h3", text: start_text("ai_way.title"))
    expect(ai_way).to have_button(count: 2)
    expect(ai_way).to have_option("js-projekt-file-import-trigger", "file_import_button")
    expect(ai_way).to have_option("js-projekt-prompt-trigger", "prompt_button")

    expect(own_way).to have_css("h3", text: start_text("own_way.title"))
    expect(own_way).to have_button(count: 2)
    expect(own_way).to have_option("js-projekt-template-trigger", "template_button")
    expect(own_way).to have_option("js-projekt-empty-block-trigger", "empty_block_button")
  end

  it "shows every option with its description" do
    render_inline Projekts::ContentStartSectionComponent.new(projekt)

    %w[file_import_button prompt_button template_button empty_block_button].each do |option|
      description = start_text("#{option}.description")

      expect(page).to have_css(".projekt-content-start-button--description", exact_text: description)
    end
  end

  it "keeps every button reachable by keyboard" do
    render_inline Projekts::ContentStartSectionComponent.new(projekt)

    expect(page).to have_button(count: 9, visible: :all)
    expect(page).to have_no_css("button[tabindex]", visible: :all)
    expect(page).to have_no_css("button[disabled]", visible: :all)
    expect(page).to have_no_css(".projekt-content-start-way--note")
  end

  it "keeps the hooks of the file form" do
    render_inline Projekts::ContentStartSectionComponent.new(projekt)

    form = page.find(".js-projekt-file-import-preview", visible: :all)

    expect(page).to have_css("input.js-projekt-file-import-input[accept='.pdf,.docx,.odt']", visible: :all)
    info = form.find(".projekt-file-import-preview-info", visible: :all)

    expect(info).to have_css(".js-projekt-file-import-icon", visible: :all)
    expect(info).to have_css(".js-projekt-file-import-filename", visible: :all)
    expect(form).to have_css("button.js-projekt-file-import-select-other", visible: :all)
    expect(form).to have_css("button.js-projekt-file-import-cancel", visible: :all)
    expect(form).to have_css("label[for='projekt-file-import-user-prompt']", visible: :all)
    expect(form).to have_css("textarea#projekt-file-import-user-prompt.js-projekt-file-import-user-prompt",
                             visible: :all)
    expect(form).to have_css("button.js-projekt-file-import-submit", visible: :all)
  end

  it "keeps the hooks of the description form and of the loader" do
    render_inline Projekts::ContentStartSectionComponent.new(projekt)

    form = page.find(".js-projekt-start-with-prompt-form", visible: :all)

    expect(form).to have_css("button.js-projekt-prompt-cancel", visible: :all)
    expect(form).to have_css("label[for='projekt-prompt-input']", visible: :all)
    expect(form).to have_css("textarea#projekt-prompt-input.js-projekt-prompt-input", visible: :all)
    expect(form).to have_css("button.js-projekt-prompt-submit", visible: :all)
    expect(page).to have_css(".js-projekt-file-import-loader[role='status'] .js-projekt-loader-message",
                             visible: :all)
  end

  context "when AI is not enabled" do
    before { allow(Ai::Settings).to receive(:ai_available?).and_return(false) }

    it "disables the way with AI and says why" do
      render_inline Projekts::ContentStartSectionComponent.new(projekt)

      expect(page).to have_css(".projekt-content-start-way.-ai.-ai-off")
      expect(ai_way).to have_css(".projekt-content-start-way--note", text: start_text("ai_way.disabled_note"))
      expect(ai_way).to have_css(".projekt-content-start-way--note", text: I18n.t("ai.disabled_note_text"))
      expect(ai_way).to have_css("button.js-projekt-file-import-trigger[disabled]")
      expect(ai_way).to have_css("button.js-projekt-prompt-trigger[disabled]")
    end

    it "leaves the own way usable" do
      render_inline Projekts::ContentStartSectionComponent.new(projekt)

      expect(own_way).to have_no_css(".projekt-content-start-way--note")
      expect(own_way).to have_css("button.js-projekt-template-trigger:not([disabled])")
      expect(own_way).to have_css("button.js-projekt-empty-block-trigger:not([disabled])")
    end
  end
end

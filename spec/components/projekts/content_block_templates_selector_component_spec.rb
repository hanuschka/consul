require "rails_helper"

describe Projekts::ContentBlockTemplatesSelectorComponent do
  let(:dialog) { page.find("dialog#contentBlockTemplatesModal", visible: :all) }

  def selector_text(key)
    I18n.t("custom.projekt.content_block_templates_selector.#{key}")
  end

  before { allow(Ai::Settings).to receive(:ai_available?).and_return(true) }

  it "names the dialog by its title" do
    render_inline Projekts::ContentBlockTemplatesSelectorComponent.new

    expect(dialog["aria-labelledby"]).to eq "contentBlockTemplatesTitle"
    expect(dialog).to have_css("h2#contentBlockTemplatesTitle", exact_text: selector_text("title"),
                                                                 visible: :all)
  end

  it "offers the blank block, the AI and a named close button" do
    render_inline Projekts::ContentBlockTemplatesSelectorComponent.new

    expect(dialog).to have_css("button.js-add-blank-content-block",
                               text: selector_text("blank_create_button.label"), visible: :all)
    expect(dialog).to have_css("button.js-open-create-content-block-with-ai",
                               text: selector_text("ai_create_button.label"), visible: :all)
    expect(dialog).to have_css("button.js-shared-modal-close[aria-label='#{I18n.t("application.close")}']",
                               visible: :all)
  end

  it "keeps the spinner, the error with retry and the container for the templates" do
    render_inline Projekts::ContentBlockTemplatesSelectorComponent.new

    expect(dialog).to have_css(".js-content-block-templates-spinner", visible: :all)
    expect(dialog).to have_css(".js-content-block-templates-error[role='alert']", visible: :all)
    expect(dialog).to have_css(".js-content-block-templates-error .js-content-block-templates-retry",
                               visible: :all)
    expect(dialog).to have_css(".js-content-block-templates-selector--inner", visible: :all)
  end

  describe "in the newsletter editor" do
    it "has its own title and context and no blank block" do
      render_inline Newsletters::ContentBlockTemplatesSelectorComponent.new

      title = I18n.t("custom.newsletters.content_block_templates_selector.title")

      expect(dialog["data-saved-content-block-context"]).to eq "newsletter"
      expect(dialog).to have_css("h2#contentBlockTemplatesTitle", exact_text: title, visible: :all)
      expect(dialog).to have_no_css(".js-add-blank-content-block", visible: :all)
      expect(dialog).to have_css(".js-open-create-content-block-with-ai", visible: :all)
    end
  end
end

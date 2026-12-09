require "rails_helper"

# The two forms behind the start of an empty project page (galerie/projektstart, round 2):
# way back to the choice, drop area, a button that says what is missing, suggestions.
describe "The forms at the start of an empty project page", type: :system do
  let(:projekt) { create(:projekt) }

  def start_text(key)
    I18n.t("custom.projekts.content_start_section.#{key}")
  end

  def active_element_classes
    page.evaluate_script("document.activeElement.className")
  end

  before do
    allow(Ai::Settings).to receive(:ai_available?).and_return(true)
    login_as(create(:administrator).user)
    visit page_path(projekt.page.slug)
    expect(page).to have_css(".js-content-start-section", visible: :visible)
  end

  describe "page from a document" do
    before { find(".js-projekt-file-import-trigger").click }

    it "shows the drop area first and names what is missing instead of greying out the button" do
      expect(page).to have_button(start_text("back"))
      expect(page).to have_css(".js-projekt-file-import-drop", visible: :visible)
      expect(page).to have_no_css(".projekt-file-import-preview-header", visible: :visible)

      click_button start_text("file_import_preview.submit")

      expect(page).to have_css(".js-projekt-file-import-error", visible: :visible,
                                                                text: start_text("file_import_preview.missing_file"))
      expect(page).to have_css(".js-projekt-file-import-drop.-error")
      expect(active_element_classes).to include "js-projekt-file-import-drop"
    end

    it "turns the drop area into the row of the chosen file" do
      click_button start_text("file_import_preview.submit")
      page.execute_script("$('.js-projekt-file-import-input').show()")
      find(".js-projekt-file-import-input").set(Rails.root.join("spec/fixtures/files/clippy.pdf").to_s)

      expect(page).to have_css(".projekt-file-import-preview-header", visible: :visible, text: "clippy.pdf")
      expect(page).to have_css(".js-projekt-file-import-size", text: "MB")
      expect(page).to have_no_css(".js-projekt-file-import-drop", visible: :visible)
      expect(page).to have_no_css(".js-projekt-file-import-error", visible: :visible)
      expect(page).to have_button(start_text("file_import_preview.select_another_file"))
    end

    it "writes a suggestion into the hints, once" do
      suggestion = I18n.t("custom.projekts.content_start_section.file_import_preview.suggestions").first

      click_button suggestion[:label]
      click_button suggestion[:label]

      expect(find("#projekt-file-import-user-prompt").value).to eq suggestion[:text]
    end

    it "goes back to the four options" do
      click_button start_text("back")

      expect(page).to have_css(".js-projekt-content-start-buttons", visible: :visible)
      expect(page).to have_no_css(".js-projekt-file-import-preview", visible: :visible)
    end
  end

  describe "describe the project" do
    before { find(".js-projekt-prompt-trigger").click }

    it "says at the field that a description is missing and clears it while typing" do
      expect(page).to have_css("#projekt-prompt-help", text: start_text("prompt_form.help"))

      click_button start_text("prompt_form.submit")

      expect(page).to have_css(".js-projekt-prompt-error", visible: :visible, text: start_text("prompt_form.missing"))
      expect(page).to have_css("#projekt-prompt-input.-error")

      fill_in "projekt-prompt-input", with: "Neuer Spielplatz"

      expect(page).to have_no_css(".js-projekt-prompt-error", visible: :visible)
      expect(page).to have_no_css("#projekt-prompt-input.-error")
    end

    it "goes back to the four options" do
      click_button start_text("back")

      expect(page).to have_css(".js-projekt-content-start-buttons", visible: :visible)
      expect(page).to have_no_css(".js-projekt-start-with-prompt-form", visible: :visible)
    end
  end
end

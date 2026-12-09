require "rails_helper"

describe "Projekt import guidelines and saved prompts in /adm", type: :request do
  let(:projekt_manager) { create(:projekt_manager).user }
  let(:other_projekt_manager) { create(:projekt_manager).user }
  let(:admin) { create(:administrator).user }
  let(:citizen) { create(:user) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def setting_value(key)
    Setting.find_by(key: key)&.value
  end

  def create_prompt(name: "Jugendbeteiligung", body: "Sprich Jugendliche mit „du“ an.", format: nil)
    post adm_projekts_imports_prompts_path(format: format), params: {
      projekt_import_prompt: { name: name, body: body }
    }, as: (format == :json ? :json : nil)
  end

  describe "a projekt manager" do
    before { login_as(projekt_manager) }

    it "opens the page with the guidelines and the saved prompts" do
      get adm_projekts_imports_prompts_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("adm.projekts.imports.guidelines.form.guidelines_label"))
      expect(response.body).to include(I18n.t("adm.projekts.imports.guidelines.read_only.empty"))
      expect(response.body).to include(I18n.t("adm.projekts.imports.prompts.index.empty_title"))
    end

    it "saves, edits and deletes a prompt" do
      expect { create_prompt }.to change(ProjektImportPrompt, :count).by(1)
      expect(response).to redirect_to(adm_projekts_imports_prompts_path)

      prompt = ProjektImportPrompt.last
      expect(prompt.user).to eq projekt_manager

      patch adm_projekts_imports_prompt_path(prompt), params: {
        projekt_import_prompt: { name: "Jugendbeteiligung", body: "Halte die Texte kurz." }
      }

      expect(prompt.reload.body).to eq "Halte die Texte kurz."

      expect { delete adm_projekts_imports_prompt_path(prompt) }
        .to change(ProjektImportPrompt, :count).by(-1)
    end

    it "edits and deletes a prompt another user saved" do
      prompt = ProjektImportPrompt.create!(name: "Jugendbeteiligung", body: "a", user: other_projekt_manager)

      patch adm_projekts_imports_prompt_path(prompt), params: {
        projekt_import_prompt: { name: "Jugendbeteiligung", body: "b" }
      }

      expect(prompt.reload.body).to eq "b"

      expect { delete adm_projekts_imports_prompt_path(prompt) }
        .to change(ProjektImportPrompt, :count).by(-1)
    end

    it "shows the form again when the name is taken" do
      ProjektImportPrompt.create!(name: "Jugendbeteiligung", body: "a")

      expect { create_prompt(name: "jugendbeteiligung") }.not_to change(ProjektImportPrompt, :count)
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "saves a prompt from an import form over JSON" do
      create_prompt(format: :json)

      expect(response).to have_http_status(:created)
      expect(response.parsed_body).to include(
        "name" => "Jugendbeteiligung",
        "body" => "Sprich Jugendliche mit „du“ an.",
        "url" => adm_projekts_imports_prompt_path(ProjektImportPrompt.last, format: :json)
      )
    end

    it "answers a JSON save with the reason it failed" do
      create_prompt(name: "", format: :json)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body["errors"]).to be_present
    end

    it "reads the guidelines but cannot change them" do
      set_setting(ProjektImports::PlatformGuidelines::GUIDELINES_SETTING_KEY, "Sprich alle mit „Sie“ an.")

      get adm_projekts_imports_prompts_path

      expect(response.body).to include("Sprich alle mit „Sie“ an.")
      expect(response.body).not_to include('id="projekt-import-guidelines-form"')

      patch adm_projekts_imports_guidelines_path, params: {
        projekt_import_guidelines: { guidelines: "Etwas anderes" }
      }

      expect(setting_value(ProjektImports::PlatformGuidelines::GUIDELINES_SETTING_KEY))
        .to eq "Sprich alle mit „Sie“ an."
    end

    it "offers a prompt another user saved when importing from a URL or a file" do
      prompt = ProjektImportPrompt.create!(
        name: "Barrierefreies Beteiligungsprojekt", body: "Leichte Sprache", user: admin
      )

      get new_adm_projekts_imports_from_url_path

      expect(response.body).to include("Barrierefreies Beteiligungsprojekt")
      expect(response.body).to include(%(data-url="#{adm_projekts_imports_prompt_path(prompt, format: :json)}"))
      expect(response.body).not_to include("Leichte Sprache")

      get new_adm_projekts_imports_from_file_path

      expect(response.body).to include("Barrierefreies Beteiligungsprojekt")
    end

    it "offers saved prompts in the import chat" do
      prompt = ProjektImportPrompt.create!(name: "Jugendbeteiligung", body: "Halte die Texte kurz.")
      projekt_import = create(
        :projekt_import,
        user: projekt_manager,
        status: "chatting",
        ai_result: { "title" => "Spielplatz am See" }
      )
      ai_chat = AiChat.create!(resource: projekt_import)
      ai_chat.ai_chat_messages.create!(role: "assistant", content: "Hallo", status: "completed")

      get adm_projekts_import_chat_path(projekt_import)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("adm.projekts.imports.saved_prompts.insert_blank"))
      expect(response.body).to include(%(data-url="#{adm_projekts_imports_prompt_path(prompt, format: :json)}"))
    end

    it "hands out a prompt's text when it is picked" do
      prompt = ProjektImportPrompt.create!(name: "Jugendbeteiligung", body: "Halte die Texte kurz.", user: admin)

      get adm_projekts_imports_prompt_path(prompt, format: :json)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("name" => "Jugendbeteiligung", "body" => "Halte die Texte kurz.")
    end

    it "opens the edit page when a prompt's address is opened in the browser" do
      prompt = ProjektImportPrompt.create!(name: "Jugendbeteiligung", body: "Halte die Texte kurz.")

      get adm_projekts_imports_prompt_path(prompt)

      expect(response).to redirect_to(edit_adm_projekts_imports_prompt_path(prompt))
    end

    it "leaves an import started with a prompt untouched when the prompt is deleted" do
      prompt = ProjektImportPrompt.create!(name: "Jugendbeteiligung", body: "Halte die Texte kurz.")
      allow(ProjektImports::FromUrlJob).to receive(:perform_later)

      post adm_projekts_imports_from_url_path, params: {
        source_url: "https://www.beispielstadt.de/spielplatz",
        additional_user_instructions: prompt.body
      }
      delete adm_projekts_imports_prompt_path(prompt)

      expect(ProjektImport.last.additional_user_instructions).to eq "Halte die Texte kurz."
    end
  end

  describe "an administrator" do
    before { login_as(admin) }

    it "gets the guidelines form" do
      get adm_projekts_imports_prompts_path

      expect(response.body).to include('id="projekt-import-guidelines-form"')
    end

    it "saves the platform guidelines and the AI context checkbox" do
      patch adm_projekts_imports_guidelines_path, params: {
        projekt_import_guidelines: {
          guidelines: "Sprich die Bürgerinnen und Bürger mit „Sie“ an.",
          include_evaluation_context: "1"
        }
      }

      expect(response).to redirect_to(adm_projekts_imports_prompts_path)
      expect(setting_value(ProjektImports::PlatformGuidelines::GUIDELINES_SETTING_KEY))
        .to eq "Sprich die Bürgerinnen und Bürger mit „Sie“ an."
      expect(setting_value(ProjektImports::PlatformGuidelines::INCLUDE_EVALUATION_CONTEXT_SETTING_KEY))
        .to eq "active"
    end

    it "clears the guidelines and the checkbox" do
      set_setting(ProjektImports::PlatformGuidelines::GUIDELINES_SETTING_KEY, "Alt")
      set_setting(ProjektImports::PlatformGuidelines::INCLUDE_EVALUATION_CONTEXT_SETTING_KEY, "active")

      patch adm_projekts_imports_guidelines_path, params: {
        projekt_import_guidelines: { guidelines: "", include_evaluation_context: "0" }
      }

      expect(setting_value(ProjektImports::PlatformGuidelines::GUIDELINES_SETTING_KEY)).to be nil
      expect(setting_value(ProjektImports::PlatformGuidelines::INCLUDE_EVALUATION_CONTEXT_SETTING_KEY)).to be nil
    end

    it "refuses guidelines longer than the limit" do
      patch adm_projekts_imports_guidelines_path, params: {
        projekt_import_guidelines: { guidelines: "a" * (ProjektImports::PlatformGuidelines::MAX_LENGTH + 1) }
      }

      expect(response).to redirect_to(adm_projekts_imports_prompts_path)
      expect(setting_value(ProjektImports::PlatformGuidelines::GUIDELINES_SETTING_KEY)).to be nil
    end

    it "counts a submitted line break as one character, like the browser does" do
      max_length = ProjektImports::PlatformGuidelines::MAX_LENGTH
      line = "#{"a" * 99}\r\n"
      guidelines = (line * (max_length / 100)).chomp("\r\n")

      patch adm_projekts_imports_guidelines_path, params: {
        projekt_import_guidelines: { guidelines: guidelines }
      }

      stored = setting_value(ProjektImports::PlatformGuidelines::GUIDELINES_SETTING_KEY)
      expect(stored).not_to include("\r")
      expect(stored.length).to be <= max_length
    end
  end

  describe "a user without import access" do
    before { login_as(citizen) }

    it "cannot reach the page" do
      get adm_projekts_imports_prompts_path

      expect(response).to redirect_to(root_path)
    end

    it "cannot save a prompt" do
      expect { create_prompt }.not_to change(ProjektImportPrompt, :count)
    end

    it "cannot read a prompt's text" do
      prompt = ProjektImportPrompt.create!(name: "Jugendbeteiligung", body: "Halte die Texte kurz.")

      get adm_projekts_imports_prompt_path(prompt, format: :json)

      expect(response.body).not_to include("Halte die Texte kurz.")
    end

    it "cannot change the guidelines" do
      patch adm_projekts_imports_guidelines_path, params: {
        projekt_import_guidelines: { guidelines: "Etwas anderes" }
      }

      expect(setting_value(ProjektImports::PlatformGuidelines::GUIDELINES_SETTING_KEY)).to be nil
    end
  end
end

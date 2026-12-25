require "rails_helper"

describe "Adm projekt from a template", type: :request do
  let(:admin) { create(:administrator).user }
  let(:key) { "kommunale_waermeplanung" }
  let(:details) { { placeholder_0: "Musterstadt", starts_on: "2027-03-01", ends_on: "2027-06-30" } }
  let(:start_url) { adm_projekts_imports_from_template_path(template: key) }
  let(:projekt_import) { ProjektImport.last }

  def ai(available)
    allow(Ai::Settings).to receive(:ai_available?).and_return(available)
  end

  before do
    ai(true)
    login_as(admin)
  end

  describe "choosing" do
    it "offers the templates where a projekt is created and in the import menu" do
      get new_adm_projekts_projekt_path

      expect(response.body).to include new_adm_projekts_imports_from_template_path(template: key)

      get adm_projekts_imports_path

      expect(response.body).to include new_adm_projekts_imports_from_template_path

      get new_adm_projekts_imports_from_template_path

      expect(response.body).to include "Kommunale Wärmeplanung"
    end

    it "asks for the details of the chosen one" do
      get new_adm_projekts_imports_from_template_path(template: key)

      expect(response.body).to include 'name="placeholder_0"', 'name="placeholder_2"', 'name="starts_on"'
    end

    it "leads back to the choice when the template does not exist" do
      get new_adm_projekts_imports_from_template_path(template: "gibt-es-nicht")

      expect(response.body).to include "Kommunale Wärmeplanung"

      post adm_projekts_imports_from_template_path(template: "gibt-es-nicht"), params: details

      expect(response).to redirect_to new_adm_projekts_imports_from_template_path
    end

    it "is closed to people who cannot create projekts" do
      logout
      login_as(create(:user))
      get new_adm_projekts_imports_from_template_path

      expect(response).not_to have_http_status(:ok)
    end
  end

  describe "starting" do
    it "creates a draft and no projekt, and opens the chat" do
      expect { post start_url, params: details }
        .not_to change { Projekt.count }

      expect(response).to redirect_to adm_projekts_import_chat_path(projekt_import)
      expect(projekt_import).to be_from_template
      expect(projekt_import.template_draft.name).to include "Musterstadt"

      follow_redirect!

      expect(response.body).to include I18n.t("adm.projekts.templates.chat.commands.import")
      expect(response.body).to include edit_adm_projekts_import_template_details_path(projekt_import)
      expect(response.body).not_to include I18n.t("adm.projekts.imports.chats.show.commands.regenerate")
      expect(response.body).not_to include "revealTitleImagePicker"
    end

    it "keeps what was typed when something is missing" do
      expect do
        post start_url,
             params: { placeholder_0: "", placeholder_1: "Büro Süd",
                       starts_on: "2027-06-30", ends_on: "2027-03-01" }
      end.not_to change { ProjektImport.count }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include "Büro Süd"
      expect(response.body).to include I18n.t("adm.projekts.templates.errors.ends_on_not_after_start")
      expect(response.body).to include 'href="#placeholder_0"'
    end
  end

  describe "changing the details" do
    before { post start_url, params: details }

    it "fills the form with the answers and applies the new ones" do
      get edit_adm_projekts_import_template_details_path(projekt_import)

      expect(response.body).to include 'value="Musterstadt"', 'value="2027-06-30"'

      patch adm_projekts_import_template_details_path(projekt_import),
            params: details.merge(placeholder_0: "Beispielhausen", ends_on: "2027-12-31")

      expect(response).to redirect_to adm_projekts_import_chat_path(projekt_import)
      expect(projekt_import.reload.template_draft.name).to include "Beispielhausen"
      expect(projekt_import.template_draft.ends_on).to eq Date.new(2027, 12, 31)
    end

    it "is closed once the projekt is being created" do
      projekt_import.update!(status: "submitting")
      patch adm_projekts_import_template_details_path(projekt_import),
            params: details.merge(placeholder_0: "Neu")

      expect(response).to redirect_to adm_projekts_import_path(projekt_import)
      expect(projekt_import.reload.template_draft.placeholders["Gemeinde"]).to eq "Musterstadt"
    end
  end

  describe "confirming" do
    before { post start_url, params: details }

    it "summarises the draft in the dialog of the chat" do
      get summary_adm_projekts_import_chat_path(projekt_import)

      html = response.parsed_body["html"]

      expect(html).to include "Musterstadt", "01.03.2027 – 30.06.2027", "Planungsbüro",
                             I18n.t("adm.projekts.imports.initial_message.poll_questions_count", count: 13)
    end

    it "takes the same way without the AI" do
      ai(false)
      get adm_projekts_import_path(projekt_import)

      expect(response).to redirect_to adm_projekts_import_review_path(projekt_import)

      follow_redirect!

      expect(response.body).to include "Musterstadt", execute_adm_projekts_import_review_path(projekt_import)

      expect { post execute_adm_projekts_import_review_path(projekt_import) }
        .to have_enqueued_job(ProjektImports::ExecuteImportJob).with(projekt_import.id)
      expect(response).to redirect_to adm_projekts_import_path(projekt_import)
      expect(projekt_import.reload).to be_submitting
    end

    it "does not take the fields of the review form of a copied projekt" do
      ai(false)

      expect { patch adm_projekts_import_review_path(projekt_import), params: { name: "x" } }
        .not_to change { projekt_import.reload.source_overlay }
    end
  end

  it "shows the draft in the list of imports by the name of the template" do
    post start_url, params: details
    get adm_projekts_imports_path

    expect(response.body).to include "Kommunale Wärmeplanung"
    expect(response.body).to include I18n.t("adm.projekts.imports.sources.template.label")
  end

  it "leads back to the form when the draft is discarded" do
    post start_url, params: details
    post command_adm_projekts_import_chat_path(projekt_import), params: { name: "start_over" }

    expect(response.parsed_body["redirect_path"])
      .to eq new_adm_projekts_imports_from_template_path(template: key)
  end
end

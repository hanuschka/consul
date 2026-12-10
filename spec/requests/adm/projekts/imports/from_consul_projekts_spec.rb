require "rails_helper"

describe "Adm import of a projekt from another instance", type: :request do
  let(:admin) { create(:administrator).user }
  let(:source_url) { "https://beteiligung.example.org/projekts/radweg" }
  let(:overlay) do
    {
      "name" => "Radweg Nord",
      "starts_at" => "2027-01-01",
      "ends_at" => "2027-06-30",
      "phase_names" => [
        { "source_id" => 11, "name" => "Ideen", "type" => "ProjektPhase::ProposalPhase",
          "starts_at" => "2027-01-01", "ends_at" => "2027-02-01" },
        { "source_id" => 12, "name" => "Abstimmung", "type" => "ProjektPhase::VotingPhase",
          "starts_at" => "2027-03-01", "ends_at" => "2027-04-01" }
      ]
    }
  end

  def consul_import(user: admin, **attributes)
    create(:projekt_import, { user: user, source_kind: "consul_projekt", source_url: source_url,
                              status: "chatting", title_image_mode: "none",
                              source_overlay: overlay }.merge(attributes))
  end

  describe "starting an import" do
    it "records the address, fetches the projekt in the background and shows the import" do
      login_as(admin)

      expect do
        post adm_projekts_imports_from_consul_projekt_path, params: { source_url: " #{source_url} " }
      end.to have_enqueued_job(ProjektImports::FromConsulProjektJob)

      projekt_import = ProjektImport.sole
      expect(projekt_import).to have_attributes(user: admin, source_kind: "consul_projekt", source_url: source_url,
                                                status: "pending", title_image_mode: "none")
      expect(response).to redirect_to(adm_projekts_import_path(projekt_import))
    end

    it "is open to a projekt manager" do
      login_as(create(:projekt_manager).user)

      post adm_projekts_imports_from_consul_projekt_path, params: { source_url: source_url }

      expect(ProjektImport.count).to eq 1
    end

    it "sends the admin back to the form when no address was given" do
      login_as(admin)

      post adm_projekts_imports_from_consul_projekt_path, params: { source_url: " " }

      expect(ProjektImport.count).to eq 0
      expect(response).to redirect_to(new_adm_projekts_imports_from_consul_projekt_path)
      expect(flash[:error]).to eq I18n.t("adm.projekts.imports.errors.consul_projekt.blank")
    end
  end

  describe "the review step" do
    before { login_as(admin) }

    it "is a form, not a chat" do
      projekt_import = consul_import

      get adm_projekts_import_review_path(projekt_import)

      expect(response).to have_http_status(:ok)
    end

    it "is where the import page sends the admin once the projekt was fetched" do
      projekt_import = consul_import

      get adm_projekts_import_path(projekt_import)

      expect(response).to redirect_to(adm_projekts_import_review_path(projekt_import))
    end

    it "is skipped for an import the AI prepared" do
      projekt_import = consul_import(source_kind: "file")

      get adm_projekts_import_review_path(projekt_import)

      expect(response).to redirect_to(adm_projekts_import_chat_path(projekt_import))
    end

    it "sends the admin to the projekt once the import is done, carrying its warnings" do
      projekt = create(:projekt)
      projekt_import = consul_import(
        status: "completed",
        projekt: projekt,
        warnings: [{ "message" => "Das Ende wurde nicht übernommen." }]
      )

      get adm_projekts_import_review_path(projekt_import)

      expect(response).to redirect_to(projekt_path(projekt))
      expect(flash[:warning]).to include("<li>Das Ende wurde nicht übernommen.</li>")
    end

    it "points to the warnings page when the list is too long to carry" do
      warnings = Array.new(30) { |index| { "message" => "Die Phase „Phase #{index}“ wurde nicht umbenannt." } }
      projekt_import = consul_import(status: "completed", projekt: create(:projekt), warnings: warnings)

      get adm_projekts_import_review_path(projekt_import)

      expect(flash[:warning]).to include(adm_projekts_import_warnings_path(projekt_import))
    end

    it "keeps the warnings for the projekt page when a form left open saves in the background" do
      projekt_import = consul_import(
        status: "completed",
        projekt: create(:projekt),
        warnings: [{ "message" => "Das Ende wurde nicht übernommen." }]
      )

      patch adm_projekts_import_review_path(projekt_import, format: :json), params: { name: "Radweg Süd" }

      expect(flash[:warning]).to be_nil
    end

    it "saves name, dates and phase names, keeping a phase name left empty" do
      projekt_import = consul_import

      patch adm_projekts_import_review_path(projekt_import), params: {
        name: " Radweg Süd ", starts_at: "2027-02-01", ends_at: "2027-07-31",
        phase_names: { "11" => "Vorschläge", "12" => "" }
      }

      expect(projekt_import.reload.overlay).to include(
        "name" => "Radweg Süd", "starts_at" => "2027-02-01", "ends_at" => "2027-07-31"
      )
      expect(projekt_import.overlay["phase_names"].map { |entry| entry["name"] }).to eq %w[Vorschläge Abstimmung]
      expect(projekt_import.overlay["phase_names"].first["type"]).to eq "ProjektPhase::ProposalPhase"
      expect(response).to redirect_to(adm_projekts_import_review_path(projekt_import))
    end

    it "saves in the background without leaving the form" do
      projekt_import = consul_import

      patch adm_projekts_import_review_path(projekt_import, format: :json), params: { name: "Radweg Süd" }

      expect(response).to have_http_status(:ok)
      expect(projekt_import.reload.overlay["name"]).to eq "Radweg Süd"
    end
  end

  describe "building the projekt" do
    before { login_as(admin) }

    it "saves the form and starts the build once" do
      projekt_import = consul_import

      expect do
        post execute_adm_projekts_import_review_path(projekt_import), params: { name: "Radweg Süd" }
      end.to have_enqueued_job(ProjektImports::ExecuteImportJob).with(projekt_import.id)

      expect(projekt_import.reload).to have_attributes(status: "submitting", submit_stage: nil)
      expect(projekt_import.overlay["name"]).to eq "Radweg Süd"
      expect(response).to redirect_to(adm_projekts_import_path(projekt_import))
    end

    it "keeps the form open with an error when the end date is before the start date" do
      projekt_import = consul_import

      expect do
        post execute_adm_projekts_import_review_path(projekt_import), params: {
          starts_at: "2027-03-01", ends_at: "2027-02-01"
        }
      end.not_to have_enqueued_job(ProjektImports::ExecuteImportJob)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include('href="#ends_at"')
      expect(projekt_import.reload).to have_attributes(status: "chatting")
      expect(projekt_import.overlay).to include("starts_at" => "2027-03-01", "ends_at" => "2027-02-01")
    end

    it "does not start a second build while one is running" do
      projekt_import = consul_import(status: "submitting")

      expect do
        post execute_adm_projekts_import_review_path(projekt_import), params: { name: "Anders" }
      end.not_to have_enqueued_job(ProjektImports::ExecuteImportJob)

      expect(projekt_import.reload.overlay["name"]).to eq "Radweg Nord"
      expect(response).to redirect_to(adm_projekts_import_path(projekt_import))
    end

    it "fetches the projekt again when a failed import is retried" do
      projekt_import = consul_import(status: "failed", failure_stage: "fetch_bundle", error_message: "weg")

      expect do
        post retry_adm_projekts_import_path(projekt_import)
      end.to have_enqueued_job(ProjektImports::FromConsulProjektJob).with(projekt_import.id)

      expect(projekt_import.reload).to have_attributes(status: "pending", error_message: nil, failure_stage: nil)
    end
  end

  describe "the warnings page" do
    it "lists a finished import's warnings for its owner and links to the projekt" do
      owner = create(:projekt_manager).user
      projekt = create(:projekt)
      projekt_import = consul_import(
        user: owner,
        status: "completed",
        projekt: projekt,
        warnings: [{ "message" => "Das Ende wurde nicht übernommen." }]
      )
      login_as(owner)

      get adm_projekts_import_warnings_path(projekt_import)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Das Ende wurde nicht übernommen.")
      expect(response.body).to include(projekt_path(projekt))
    end

    it "sends the admin to the import while it is not finished" do
      login_as(admin)
      projekt_import = consul_import

      get adm_projekts_import_warnings_path(projekt_import)

      expect(response).to redirect_to(adm_projekts_import_path(projekt_import))
    end
  end

  describe "who sees an import" do
    let(:owner) { create(:projekt_manager).user }
    let!(:projekt_import) { consul_import(user: owner) }

    it "is hidden from another projekt manager" do
      login_as(create(:projekt_manager).user)

      expect { get adm_projekts_import_review_path(projekt_import) }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it "is open to its owner, to administrators and to projekt managers who manage every projekt" do
      [owner, admin, create(:projekt_manager, manage_all_projekts: true).user].each do |user|
        login_as(user)

        get adm_projekts_import_review_path(projekt_import)

        expect(response).to have_http_status(:ok)
      end
    end
  end
end

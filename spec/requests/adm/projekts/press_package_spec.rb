require "rails_helper"
require "mitmachbox/error"

# The two ZIP downloads of the tab „Presse & Veröffentlichung“: the social
# media images and the press package.
describe "Project tab Presse & Veröffentlichung, ZIP downloads", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt) { create(:projekt) }
  let(:tab_path) { press_adm_projekts_projekt_path(projekt) }
  let!(:evaluation) do
    projekt.create_projekt_evaluation!(
      status: :completed, generated_at: Time.current, data: { "totals" => { "total_participants" => 12 } }
    )
  end
  let!(:phase) do
    phase = create(:proposal_phase, projekt: projekt, active: true, given_order: 1, phase_tab_name: "Ideen",
                                    start_date: Date.new(2026, 10, 12), end_date: Date.new(2026, 11, 2))
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed,
      data: { "phase_id" => phase.id, "phase_type" => phase.type, "phase_title" => phase.title,
              "stats" => { "proposals_count" => 5, "unique_participants" => 12 } }
    )
    phase
  end
  let(:saved_content) do
    { "headline" => "Das haben Sie gesagt", "dank" => "Danke!",
      "kennzahlen" => [{ "value" => "5", "label" => "Vorschläge" }], "naechste_schritte" => "Der Rat entscheidet." }
  end
  let(:grover_calls) { [] }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(false)
    set_setting("org_name", "Stadt Beispiel")
    projekt.page.update!(title: "Neue Bibliothek", slug: "neue-bibliothek")
    Press::Content.new(projekt).save!(saved_content) if saved_content
    calls = grover_calls
    allow(Grover).to receive(:new) do |html, **options|
      calls << { html: html, options: options }
      instance_double(Grover, to_png: "\x89PNG\r\n\x1A\nfake".b)
    end
    login_as(admin)
  end

  def social_path
    press_social_zip_adm_projekts_projekt_path(projekt)
  end

  def package_path
    press_package_adm_projekts_projekt_path(projekt)
  end

  def page
    Capybara.string(response.body)
  end

  def zip_entries(body)
    names = {}
    Zip::InputStream.open(StringIO.new(body)) do |zip|
      while (entry = zip.get_next_entry)
        names[entry.name] = zip.read
      end
    end
    names
  end

  def stub_grover_error(error)
    allow(Grover).to receive(:new).and_return(instance_double(Grover).tap { |grover|
      allow(grover).to receive(:to_png).and_raise(error)
    })
  end

  def save_texts(texts)
    setting = ProjektPressSetting.for(projekt)
    setting.texts = texts
    setting.save!
  end

  describe "the social media ZIP" do
    it "sends the four squares as application/zip" do
      travel_to Time.zone.local(2026, 11, 30, 10) do
        get social_path
      end

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "application/zip"
      expect(response.headers["Content-Disposition"]).to include("attachment")
      expect(response.headers["Content-Disposition"]).to include("social-media-neue-bibliothek-2026-11-30.zip")
      expect(zip_entries(response.body).keys).to eq %w[
        ergebnis-neue-bibliothek-2026-11-30.png kennzahl-neue-bibliothek-2026-11-30.png
        teilnahme-neue-bibliothek-2026-11-30.png so-geht-es-weiter-neue-bibliothek-2026-11-30.png
      ]
    end

    it "adds fehlt.txt naming the part that overflows and still sends the rest" do
      allow_any_instance_of(Press::Graphics).to receive(:png).and_wrap_original do |original, variant|
        raise Press::Graphics::Overflow, %w[headline] if variant == "ergebnis"

        original.call(variant)
      end

      get social_path

      expect(response).to have_http_status(:ok)
      files = zip_entries(response.body)
      expect(files["fehlt.txt"].force_encoding("UTF-8")).to eq(
        "Nicht im Paket: Ergebnis.\nErgebnis: Ein Text ist für die Grafik zu lang: Überschrift. Bitte kürzen.\n"
      )
      expect(files.keys.size).to eq 4
      expect(files.keys.grep(/\Aergebnis/)).to be_empty
    end

    it "redirects with graphics.unavailable when Chrome cannot render at all, never a 500" do
      stub_grover_error(Grover::JavaScript::Error.new("Could not find Chrome (ver. 156.0.8078.47)."))

      get social_path

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq "Die Grafik lässt sich gerade nicht erzeugen. Bitte später noch einmal versuchen."
    end

    it "renders only once when Grover times out" do
      stub_grover_error(Grover::JavaScript::TimeoutError.new("Waiting failed"))

      get social_path

      expect(response).to redirect_to(tab_path)
      expect(Grover).to have_received(:new).once
    end

    context "without anything to draw" do
      let(:saved_content) { nil }

      before { phase.projekt_phase_evaluation.update!(data: phase.projekt_phase_evaluation.data.merge("stats" => { "proposals_count" => 5 })) }

      it "redirects with graphics.unavailable without starting Chrome" do
        get social_path

        expect(response).to redirect_to(tab_path)
        expect(flash[:alert]).to eq "Die Grafik lässt sich gerade nicht erzeugen. Bitte später noch einmal versuchen."
        expect(Grover).not_to have_received(:new)
      end
    end
  end

  describe "the press package" do
    before { save_texts("press_release" => { "text" => "Es war ein Erfolg.\n\nDanke." }) }

    it "sends the package as application/zip with the texts, infographics and caption" do
      travel_to Time.zone.local(2026, 11, 30, 10) do
        get package_path
      end

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "application/zip"
      expect(response.headers["Content-Disposition"]).to include("pressepaket-neue-bibliothek-2026-11-30.zip")
      files = zip_entries(response.body)
      expect(files.keys).to eq %w[pressemitteilung.docx infografik.png infografik-graustufen.png bildunterschrift.txt]
      expect(files["bildunterschrift.txt"].force_encoding("UTF-8"))
        .to eq "Ergebnisse der Beteiligung „Neue Bibliothek“ (Grafik).\n\nGrafik: Stadt Beispiel\n"
    end

    it "keeps the texts and adds fehlt.txt when Chrome is down, with one render attempt only" do
      stub_grover_error(Grover::JavaScript::TimeoutError.new("Waiting failed"))

      get package_path

      expect(response).to have_http_status(:ok)
      files = zip_entries(response.body)
      expect(files.keys).to eq %w[pressemitteilung.docx bildunterschrift.txt fehlt.txt]
      expect(files["fehlt.txt"].force_encoding("UTF-8")).to eq "Nicht im Paket: Infografik, Infografik in Graustufen.\n"
      expect(Grover).to have_received(:new).once
    end

    context "with nothing to put in" do
      let(:saved_content) { nil }

      before { save_texts({}) }

      it "redirects with graphics.unavailable" do
        get package_path

        expect(response).to redirect_to(tab_path)
        expect(flash[:alert]).to eq "Die Grafik lässt sich gerade nicht erzeugen. Bitte später noch einmal versuchen."
      end
    end

    context "with a Mitmachbox phase whose press photo the platform cannot deliver" do
      let(:mitmachbox_phase) do
        phase = create(:mitmachbox_phase, projekt: projekt, active: true, given_order: 2, mitmachbox_survey_id: 7)
        evaluation.projekt_phase_evaluations.create!(
          projekt_phase: phase, status: :completed,
          data: { "phase_id" => phase.id, "phase_type" => phase.type, "phase_title" => phase.title,
                  "stats" => { "responses_total" => 40 } }
        )
        phase
      end
      let(:surveys) { instance_double(Mitmachbox::Resources::Surveys, find: { "project" => { "id" => "proj-1" } }) }
      let(:reports) { instance_double(Mitmachbox::Resources::Reports, find: {}) }
      let(:project_results) do
        instance_double(Mitmachbox::Resources::ProjectResults).tap do |results|
          allow(results).to receive(:social_graphic_png).and_raise(Mitmachbox::ConnectionError)
        end
      end
      let(:client) do
        instance_double(Mitmachbox::Client, surveys: surveys, reports: reports, project_results: project_results)
      end

      before do
        mitmachbox_phase
        allow(Mitmachbox).to receive(:configured?).and_return(true)
        allow(Mitmachbox::Client).to receive(:new).and_return(client)
      end

      it "sends the rest and names the Pressefoto in fehlt.txt" do
        get package_path

        expect(response).to have_http_status(:ok)
        files = zip_entries(response.body)
        expect(files.keys).not_to include("pressefoto.png")
        expect(files["fehlt.txt"].force_encoding("UTF-8")).to eq "Nicht im Paket: Pressefoto.\n"
        expect(project_results).to have_received(:social_graphic_png).with("proj-1", "pressefoto", backdrop: nil)
      end
    end
  end

  describe "authorization" do
    it "lets a project manager download both" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :manage, projekt: projekt, projekt_manager: manager)
      login_as(manager.user)

      get social_path
      expect(response).to have_http_status(:ok)

      get package_path
      expect(response).to have_http_status(:ok)
    end

    it "refuses a manager who may only handle contributions" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :moderate, projekt: projekt, projekt_manager: manager)
      login_as(manager.user)

      get social_path
      expect(response).to redirect_to(root_path)

      get package_path
      expect(response).to redirect_to(root_path)
      expect(Grover).not_to have_received(:new)
    end

    it "refuses a user without a role" do
      login_as(create(:user))

      get social_path
      expect(response).to redirect_to(root_path)

      get package_path
      expect(response).to redirect_to(root_path)
      expect(Grover).not_to have_received(:new)
    end
  end

  describe "the buttons on the tab" do
    it "links both downloads outside Turbo, with the hint" do
      get tab_path

      expect(response).to have_http_status(:ok)
      expect(Grover).not_to have_received(:new)
      social_link = page.find("#press-graphics a[href=\"#{social_path}\"]")
      expect(social_link.text).to include("Alle herunterladen (ZIP)")
      expect(social_link["data-turbo"]).to eq "false"

      press = page.find("#press-press-graphics")
      package_link = press.find("a[href=\"#{package_path}\"]")
      expect(package_link.text).to include("Pressepaket herunterladen")
      expect(package_link["data-turbo"]).to eq "false"
      expect(press).to have_text("Ein ZIP mit Pressemitteilung und Amtsblatt-Text (DOCX), Infografik, " \
                                 "Infografik in Graustufen, Bildunterschrift und, wenn eine Mitmachbox-Phase dabei ist, " \
                                 "dem Pressefoto.")
    end

    context "with a drafted text but nothing to draw" do
      let(:saved_content) { nil }

      before do
        phase.projekt_phase_evaluation.update!(data: phase.projekt_phase_evaluation.data.merge("stats" => { "proposals_count" => 5 }))
        save_texts("amtsblatt" => { "text" => "Amtlicher Text." })
      end

      it "offers the press package but no social ZIP" do
        get tab_path

        expect(page).to have_css("a[href=\"#{package_path}\"]")
        expect(page).not_to have_css("a[href=\"#{social_path}\"]")
      end
    end

    context "without anything to draw or write" do
      let(:saved_content) { nil }

      before { phase.projekt_phase_evaluation.update!(data: phase.projekt_phase_evaluation.data.merge("stats" => { "proposals_count" => 5 })) }

      it "offers no ZIP" do
        get tab_path

        expect(page).not_to have_css("a[href=\"#{social_path}\"]")
        expect(page).not_to have_css("a[href=\"#{package_path}\"]")
      end
    end
  end
end

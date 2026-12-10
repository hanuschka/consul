require "rails_helper"
require "mitmachbox/error"

# The section „Ergebnis-Tafel“ (or „Ergebnis-Folie“ for a Dauertafel) of a
# Mitmachbox phase, in a frame on the project's press page. The platform builds the board from the
# released key figures and renders preview, PDF and picture; Consul edits the
# texts and the figures and chooses the surveys it draws on.
describe "Adm Mitmachbox result board", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt) { create(:projekt) }
  let!(:projekt_phase) { create(:mitmachbox_phase, projekt: projekt) }
  let(:survey) { { "id" => 7, "title" => "Umfrage", "state" => "open", "project" => { "id" => 3 } } }

  let(:tafel_source) { "design" }
  let(:project) do
    { "id" => 3, "content" => {}, "content_limits" => {}, "design" => {}, "brand_colors" => {},
      "style_direction" => "klar", "style_directions" => [], "assets" => [], "tafel_source" => tafel_source,
      "foil_source" => "generated", "design_errors" => [], "print_warnings" => [], "updated_at" => "2026-11-10T09:30:00Z" }
  end

  let(:limits) do
    { "platform_header" => 60, "headline" => 40, "dank" => 80, "value" => 10, "label" => 70, "naechste_schritte" => 240 }
  end
  let(:saved_content) do
    { "platform_header" => "Stadt Beispiel", "headline" => "Das haben Sie gesagt", "dank" => "Danke an 412 Menschen",
      "kennzahlen" => [{ "value" => "412", "label" => "Teilnahmen" }, { "value" => "73 %", "label" => "mehr Schatten" },
                       { "value" => "3", "label" => "Orte" }],
      "naechste_schritte" => "Der Rat berät im Januar." }
  end
  let(:figure_options) do
    [{ "value" => "412", "label" => "Teilnahmen", "survey_id" => 7, "survey_title" => "Spielplatz" },
     { "value" => "9", "label" => "Tage", "survey_id" => 7, "survey_title" => "Spielplatz" }]
  end
  let(:result_tafel) do
    { "available" => true, "saved" => true, "stale" => false, "content" => saved_content,
      "prefill" => { "dank" => "Danke", "kennzahlen" => [] }, "figure_options" => figure_options,
      "limits" => limits, "updated_at" => "2026-11-28T10:00:00Z" }
  end
  let(:results) do
    { "available" => true,
      "sources" => [{ "survey_id" => 7, "title" => "Spielplatz", "selectable" => true, "selected" => true }] }
  end

  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys, find: survey) }
  let(:projects) { instance_double(Mitmachbox::Resources::Projects, find: project, tafel_png: "PNG", foil_png: "FPNG") }
  let(:print_orders) do
    instance_double(Mitmachbox::Resources::PrintOrders, list: { "data" => [], "options" => { "enabled" => false } })
  end
  let(:project_results) do
    instance_double(Mitmachbox::Resources::ProjectResults,
                    result_tafel: result_tafel, find: results, update_result_tafel: result_tafel,
                    update_sources: results, result_tafel_png: "RESULTPNG",
                    social_graphics: { "graphics" => [], "press" => [], "backdrops" => {} },
                    social_graphic_png: "PRESSPNG",
                    result_tafel_pdf: "%PDF ergebnis", result_foil_pdf: "%PDF ergebnisfolie")
  end
  let(:client) do
    instance_double(Mitmachbox::Client, surveys: surveys, projects: projects, print_orders: print_orders,
                                        project_results: project_results)
  end

  let(:section_path) { mitmachbox_result_tafel_section_adm_projekts_phase_path(projekt_phase) }
  let(:back_path) { press_adm_projekts_projekt_path(projekt, anchor: "mitmachbox_result_tafel") }
  let(:save_path) { mitmachbox_result_tafel_adm_projekts_phase_path(projekt_phase) }
  let(:sources_path) { mitmachbox_result_sources_adm_projekts_phase_path(projekt_phase) }
  let(:preview_path) { mitmachbox_result_tafel_preview_adm_projekts_phase_path(projekt_phase) }
  let(:pdf_path) { mitmachbox_result_tafel_pdf_adm_projekts_phase_path(projekt_phase) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    allow(Mitmachbox::TafelDefaults).to receive(:call).and_return(:skipped)
    login_as(admin)
  end

  def t_res(key, **options)
    I18n.t("adm.projekts.phases.mitmachbox_result_tafel.#{key}", locale: :de, **options)
  end

  def section(body)
    Nokogiri::HTML(body).at_css("#mitmachbox-result-tafel")
  end

  def field(body, name)
    section(body).at_css("[name='#{name}']")
  end

  describe "the section" do
    it "shows the hint while no key figures are released" do
      allow(project_results).to receive(:result_tafel).and_return("available" => false, "limits" => limits)

      get section_path

      expect(response).to have_http_status(:ok)
      expect(section(response.body).text).to include(t_res("title"), t_res("unavailable"))
      expect(field(response.body, "result_tafel[headline]")).to be_nil
      expect(project_results).to have_received(:find).with(3)
      expect(project_results).not_to have_received(:social_graphics)
    end

    it "offers the saved board with the platform's limits and the preview" do
      get section_path

      body = response.body
      expect(field(body, "result_tafel[platform_header]")["value"]).to eq("Stadt Beispiel")
      expect(field(body, "result_tafel[headline]")["maxlength"]).to eq("40")
      expect(field(body, "result_tafel[dank]")["value"]).to eq("Danke an 412 Menschen")
      expect(field(body, "result_tafel[naechste_schritte]").text.strip).to eq("Der Rat berät im Januar.")

      values = section(body).css("input[name='result_tafel[kennzahlen][][value]']")
      expect(values.size).to eq(4)
      expect(values.map { |input| input["value"].to_s }).to eq(["412", "73 %", "3", ""])
      expect(values.map { |input| input["maxlength"] }.uniq).to eq(["10"])
      expect(section(body).css("input[name='result_tafel[kennzahlen][][label]']").first["maxlength"]).to eq("70")

      expect(section(body).css("option").map(&:text))
        .to include("412 · Teilnahmen (#{projekt_phase.title})", "9 · Tage (#{projekt_phase.title})")
      expect(section(body).at_css("img")["src"]).to start_with(preview_path)
      expect(section(body).text).to include(t_res("download_pdf"))

      # Downloads render on the platform: Turbo must neither prefetch nor fetch twice.
      expect(section(body).at_css("a[href='#{pdf_path}']")["data-turbo"]).to eq("false")
      expect(section(body).text).not_to include(t_res("sources"))
    end

    it "names a survey of no phase of this project by the platform's title" do
      allow(project_results).to receive(:result_tafel).and_return(
        result_tafel.merge("figure_options" => [{ "value" => "5", "label" => "Orte", "survey_id" => 99,
                                                  "survey_title" => "Andere Umfrage" }])
      )

      get section_path

      expect(section(response.body).css("option").map(&:text)).to include("5 · Orte (Andere Umfrage)")
    end

    # --- 71: the press figures as a starting point ---
    context "with saved press figures" do
      before do
        ProjektPressSetting.for(projekt).update!(
          content: { "headline" => "Ihre Stimme zählt", "dank" => "Danke an alle",
                     "kennzahlen" => [{ "value" => "40", "label" => "Antworten" }],
                     "naechste_schritte" => "Der Stadtrat berät im Februar." }
        )
      end

      it "offers to take them over into the board, without saving" do
        get section_path

        button = section(response.body).at_css("button[data-action$='#fromPress']")
        expect(button.text).to include(t_res("from_press"))
        expect(button["type"]).to eq("button")
        expect(JSON.parse(button["data-press"])).to include(
          "headline" => "Ihre Stimme zählt", "dank" => "Danke an alle",
          "kennzahlen" => [{ "value" => "40", "label" => "Antworten" }],
          "naechste_schritte" => "Der Stadtrat berät im Februar."
        )
        expect(section(response.body).text).to include(t_res("from_press_hint"))
      end
    end

    it "offers no take-over while no press figures are saved" do
      get section_path

      expect(section(response.body).at_css("button[data-action$='#fromPress']")).to be_nil
    end

    it "has the copy for the take-over in both languages" do
      expect(t_res("from_press")).to eq("Aus „Zahlen für Grafiken und Texte“ übernehmen")
      expect(I18n.t("adm.projekts.phases.mitmachbox_result_tafel.from_press", locale: :en))
        .to eq("Take over from “Figures for graphics and texts”")
    end

    # --- 72: a note while the preview renders ---
    it "says that the preview is being made until the picture is there" do
      get section_path

      loading = section(response.body).at_css("[data-mitmachbox-preview-loading]")
      expect(loading.text.strip).to eq(t_res("preview_loading"))
      expect(loading["hidden"]).to be_nil
      expect(section(response.body).at_css("img")["onload"]).to include("previousElementSibling")
      expect(section(response.body).at_css("img")["onerror"]).to include("previousElementSibling")
    end

    it "shortens a long survey title in the take-over select and keeps it whole on hover" do
      long = "Bürgerbefragung zur Neugestaltung des Marktplatzes und der angrenzenden Straßen"
      allow(project_results).to receive(:result_tafel).and_return(
        result_tafel.merge("figure_options" => [{ "value" => "412", "label" => "Teilnahmen",
                                                  "survey_title" => long }])
      )

      get section_path

      option = section(response.body).at_css("select#result_tafel_take_over_0 option[value='0']")
      expect(option.text).to eq("412 · Teilnahmen (Bürgerbefragung zur Neugestaltung des…)")
      expect(option["title"]).to eq(long)
    end

    it "labels the empty option of the take-over select and tells where an overflow is named" do
      get section_path

      select = section(response.body).at_css("select#result_tafel_take_over_0")
      expect(select.at_css("option[value='']").text.strip).to eq(t_res("take_over"))

      hidden = section(response.body).css("p[hidden]").map { |note| note.text.strip }
      expect(hidden).to eq([I18n.t("adm.projekts.phases.mitmachbox_tafel.preview.unavailable", locale: :de),
                            t_res("preview_overflow_hint")])
      expect(section(response.body).at_css("img")["onerror"]).to include("nextElementSibling")
    end

    it "has the copy for the overflow hint in both languages" do
      expect(t_res("preview_overflow_hint")).to eq("Ist ein Text zu lang für die Tafel, nennt der PDF-Download den Grund.")
      expect(I18n.t("adm.projekts.phases.mitmachbox_result_tafel.preview_overflow_hint", locale: :en))
        .to eq("If a text is too long for the board, the PDF download names the reason.")
      expect(t_res("sources_empty")).to eq("Bitte mindestens eine Umfrage auswählen.")
      expect(I18n.t("adm.projekts.phases.mitmachbox_result_tafel.sources_empty", locale: :en))
        .to eq("Please select at least one survey.")
    end

    it "prefills an unsaved board" do
      allow(project_results).to receive(:result_tafel).and_return(
        result_tafel.merge("saved" => false, "content" => nil,
                           "prefill" => { "dank" => "Danke an alle", "kennzahlen" => [{ "value" => "5", "label" => "Orte" }] })
      )

      get section_path

      expect(field(response.body, "result_tafel[dank]")["value"]).to eq("Danke an alle")
      expect(section(response.body).css("input[name='result_tafel[kennzahlen][][value]']").first["value"]).to eq("5")
    end

    it "warns when the key figures changed since the last save" do
      allow(project_results).to receive(:result_tafel).and_return(result_tafel.merge("stale" => true))

      get section_path

      expect(section(response.body).text).to include(t_res("stale"))
    end

    context "on a Dauertafel" do
      let(:tafel_source) { "foil" }

      it "shows the result foil without header, picture or preview image" do
        get section_path

        expect(section(response.body).at_css("a[href='#{pdf_path}?kind=foil']")["data-turbo"]).to eq("false")

        body = response.body
        expect(section(body).text).to include(t_res("title_foil"), t_res("foil_preview_hint"), t_res("download_foil_pdf"))
        expect(field(body, "result_tafel[platform_header]")).to be_nil
        expect(section(body).at_css("img")).to be_nil
        expect(section(body).at_css("a[href='#{pdf_path}?kind=foil']")).to be_present
      end
    end

    it "lists the surveys to draw on when more than one has released figures" do
      allow(project_results).to receive(:find).and_return(
        "available" => true,
        "sources" => [{ "survey_id" => 7, "title" => "Runde 1", "selectable" => true, "selected" => true },
                      { "survey_id" => 8, "title" => "Runde 2", "selectable" => true, "selected" => false },
                      { "survey_id" => 9, "title" => "Ohne Kernaussagen", "selectable" => false, "selected" => false }]
      )

      get section_path

      boxes = section(response.body).css("input[name='survey_ids[]']")
      expect(section(response.body).text).to include(t_res("sources"))
      expect(boxes.map { |box| [box["value"], box["checked"].present?] }).to eq([["7", true], ["8", false]])
    end

    it "shows the list while the board is unavailable and no survey is selected, so the choice can be undone" do
      allow(project_results).to receive(:result_tafel).and_return("available" => false, "limits" => limits)
      allow(project_results).to receive(:find).and_return(
        "available" => false,
        "sources" => [{ "survey_id" => 7, "title" => "Runde 1", "selectable" => true, "selected" => false }]
      )

      get section_path

      boxes = section(response.body).css("input[name='survey_ids[]']")
      expect(boxes.map { |box| [box["value"], box["checked"].present?] }).to eq([["7", false]])
      expect(section(response.body).text).to include(t_res("no_sources"), t_res("sources"))
      expect(section(response.body).text).not_to include(t_res("unavailable"))
      expect(field(response.body, "result_tafel[headline]")).to be_nil
    end

    it "names where the key figures are released and what to do without a survey" do
      expect(t_res("unavailable")).to eq(
        "Die Ergebnis-Tafel gibt es, sobald die Kernaussagen unter „Presse & Veröffentlichung“ " \
          "freigegeben sind."
      )
      expect(t_res("no_sources")).to eq(
        "Für die Ergebnis-Tafel ist keine Umfrage ausgewählt. Bitte wählen Sie unten mindestens eine aus."
      )
      expect(I18n.t("adm.projekts.phases.mitmachbox_result_tafel.no_sources", locale: :en)).to be_present
    end

    it "shows the list while the board is unavailable and several surveys can be chosen" do
      allow(project_results).to receive(:result_tafel).and_return("available" => false, "limits" => limits)
      allow(project_results).to receive(:find).and_return(
        "available" => false,
        "sources" => [{ "survey_id" => 7, "title" => "Runde 1", "selectable" => true, "selected" => true },
                      { "survey_id" => 8, "title" => "Runde 2", "selectable" => true, "selected" => false }]
      )

      get section_path

      expect(section(response.body).css("input[name='survey_ids[]']").size).to eq(2)
    end

    it "shows no list while the board is unavailable and nothing can be chosen" do
      allow(project_results).to receive(:result_tafel).and_return("available" => false, "limits" => limits)
      allow(project_results).to receive(:find).and_return(
        "available" => false,
        "sources" => [{ "survey_id" => 7, "title" => "Runde 1", "selectable" => false, "selected" => false }]
      )

      get section_path

      expect(section(response.body).css("input[name='survey_ids[]']")).to be_empty
    end

    it "shows the hint when the sources cannot be read while the board is unavailable" do
      allow(project_results).to receive(:result_tafel).and_return("available" => false, "limits" => limits)
      allow(project_results).to receive(:find).and_raise(Mitmachbox::ConnectionError.new)

      get section_path

      expect(response).to have_http_status(:ok)
      expect(section(response.body).text).to include(t_res("unavailable"))
      expect(section(response.body).css("input[name='survey_ids[]']")).to be_empty
    end

    it "keeps a single selected survey out of the list while the board is available" do
      get section_path

      expect(section(response.body).css("input[name='survey_ids[]']")).to be_empty
    end

    it "keeps the frame when the platform does not answer for the board" do
      allow(project_results).to receive(:result_tafel).and_raise(Mitmachbox::ConnectionError.new)

      get section_path

      expect(response).to have_http_status(:ok)
      expect(Nokogiri::HTML(response.body).at_css("turbo-frame#mitmachbox_result_tafel")).to be_present
      expect(section(response.body).text).to include(t_res("unreachable"))
    end

    it "shows the message in the frame when the platform does not answer for the project" do
      allow(projects).to receive(:find).and_raise(Mitmachbox::ConnectionError.new)

      get section_path

      expect(response).to have_http_status(:ok)
      frame = Nokogiri::HTML(response.body).at_css("turbo-frame#mitmachbox_result_tafel")
      expect(frame.at_css("[role=alert]")).to be_present
      expect(section(response.body)).to be_nil
    end

    it "renders the frame without the layout, for the press page" do
      get section_path

      expect(response.body).not_to include("<html")
      expect(Nokogiri::HTML(response.body).at_css("turbo-frame#mitmachbox_result_tafel #mitmachbox-result-tafel")).to be_present
    end

    it "shows the flash of a save in the frame" do
      patch save_path, params: { result_tafel: { headline: "Ergebnis" } },
                       headers: { "Turbo-Frame" => "mitmachbox_result_tafel" }

      expect(response).to redirect_to(section_path)
      follow_redirect!
      expect(Nokogiri::HTML(response.body).at_css("turbo-frame#mitmachbox_result_tafel").text).to include(t_res("saved"))
    end

    it "escapes the platform's texts" do
      allow(project_results).to receive(:result_tafel).and_return(
        result_tafel.merge("figure_options" => [{ "value" => "1", "label" => "<b>x</b>", "survey_title" => "<i>t</i>" }])
      )

      get section_path

      expect(response.body).not_to include("<b>x</b>")
      expect(response.body).not_to include("<i>t</i>")
    end

  end

  describe "saving the board" do
    let(:params) do
      { result_tafel: { platform_header: "Stadt", headline: "Ergebnis", dank: "Danke",
                        kennzahlen: [{ value: "412", label: "Teilnahmen" }, { value: "3", label: "Orte" },
                                     { value: "9", label: "Tage" }, { value: "", label: "" }],
                        naechste_schritte: "Im Januar" } }
    end

    it "sends the texts and the filled figures" do
      patch save_path, params: params

      expect(project_results).to have_received(:update_result_tafel).with(
        3, content: { "platform_header" => "Stadt", "headline" => "Ergebnis", "dank" => "Danke",
                      "kennzahlen" => [{ "value" => "412", "label" => "Teilnahmen" }, { "value" => "3", "label" => "Orte" },
                                       { "value" => "9", "label" => "Tage" }],
                      "naechste_schritte" => "Im Januar" }
      )
      expect(response).to redirect_to(back_path)
      expect(flash[:notice]).to eq(t_res("saved"))
    end

    context "on a Dauertafel" do
      let(:tafel_source) { "foil" }

      it "sends no header" do
        patch save_path, params: params

        expect(project_results).to have_received(:update_result_tafel) do |_id, content:|
          expect(content).not_to have_key("platform_header")
        end
      end
    end

    it "shows the platform's reasons with the typed values when the board is incomplete" do
      allow(project_results).to receive(:update_result_tafel).and_raise(
        Mitmachbox::ValidationError.new("x", http_status: 422, api_code: "invalid_result_tafel",
                                             details: { "errors" => ["Es braucht mindestens 3 Kennzahlen."] })
      )

      patch save_path, params: params

      expect(response).to have_http_status(:unprocessable_entity)
      expect(section(response.body).text).to include("Es braucht mindestens 3 Kennzahlen.")
      expect(field(response.body, "result_tafel[headline]")["value"]).to eq("Ergebnis")
    end

    it "quotes the passages that name a box location, escaped" do
      allow(project_results).to receive(:update_result_tafel).and_raise(
        Mitmachbox::ValidationError.new("x", http_status: 422, api_code: "result_tafel_mentions_location",
                                             details: { "passages" => ["<b>Rathausplatz</b>"] })
      )

      patch save_path, params: params

      expect(response.body).not_to include("<b>Rathausplatz</b>")
      expect(section(response.body).text).to include("„<b>Rathausplatz</b>“")
      expect(field(response.body, "result_tafel[dank]")["value"]).to eq("Danke")
    end

    it "shows the board text with the typed values when a text does not fit the board" do
      allow(project_results).to receive(:update_result_tafel).and_raise(
        Mitmachbox::ValidationError.new("x", http_status: 422, api_code: "tafel_text_overflow",
                                             api_message: "Ein Text passt nicht in seinen Block.")
      )

      patch save_path, params: params

      expect(response).to have_http_status(:unprocessable_entity)
      expect(section(response.body).text).to include(I18n.t("adm.projekts.mitmachbox.errors.tafel_text_overflow", locale: :de))
      expect(field(response.body, "result_tafel[headline]")["value"]).to eq("Ergebnis")
    end

    it "goes back with a flash on any other failure" do
      allow(project_results).to receive(:update_result_tafel).and_raise(Mitmachbox::ConnectionError.new)

      patch save_path, params: params

      expect(response).to redirect_to(back_path)
      expect(flash[:alert]).to be_present
    end

    it "tolerates a hostile request" do
      patch save_path, params: { result_tafel: { kennzahlen: "x", headline: { a: 1 } } }

      expect(project_results).to have_received(:update_result_tafel).with(
        3, content: { "platform_header" => "", "headline" => "", "dank" => "", "kennzahlen" => [], "naechste_schritte" => "" }
      )
    end
  end

  describe "choosing the surveys" do
    it "sends the chosen survey ids" do
      patch sources_path, params: { survey_ids: %w[7 8 x] }

      expect(project_results).to have_received(:update_sources).with(3, [7, 8])
      expect(response).to redirect_to(back_path)
    end

    it "refuses an empty selection without calling the platform, which would take the board away" do
      patch sources_path
      expect(response).to redirect_to(back_path)
      expect(flash[:alert]).to eq(t_res("sources_empty"))

      patch sources_path, params: { survey_ids: [] }
      expect(flash[:alert]).to eq(t_res("sources_empty"))

      patch sources_path, params: { survey_ids: %w[x] }
      expect(flash[:alert]).to eq(t_res("sources_empty"))

      expect(project_results).not_to have_received(:update_sources)
    end

    it "maps a refusal" do
      allow(project_results).to receive(:update_sources).and_raise(
        Mitmachbox::ValidationError.new("x", http_status: 422, api_code: "invalid_sources")
      )

      patch sources_path, params: { survey_ids: %w[99] }

      expect(response).to redirect_to(back_path)
      expect(flash[:alert]).to be_present
    end
  end

  describe "preview and PDF" do
    it "proxies the picture inline" do
      get preview_path

      expect(response.media_type).to eq("image/png")
      expect(response.body).to eq("RESULTPNG")
      expect(response.headers["Content-Disposition"]).to start_with("inline")
    end

    it "answers 503 when the picture cannot be made" do
      allow(project_results).to receive(:result_tafel_png).and_raise(
        Mitmachbox::ValidationError.new("x", http_status: 422, api_code: "tafel_text_overflow")
      )

      get preview_path

      expect(response).to have_http_status(:service_unavailable)
    end

    it "sends the result board and the result foil as PDF, named by project and date" do
      allow_any_instance_of(Projekt).to receive(:title).and_return("Spielplatz Süd")
      travel_to Time.zone.parse("2026-12-04 10:00") do
        get pdf_path
        expect(response.media_type).to eq("application/pdf")
        expect(response.headers["Content-Disposition"])
          .to include("ergebnis-tafel-spielplatz-sued-2026-12-04.pdf")

        get pdf_path, params: { kind: "foil" }
        expect(response.body).to eq("%PDF ergebnisfolie")
        expect(response.headers["Content-Disposition"])
          .to include("ergebnis-folie-spielplatz-sued-2026-12-04.pdf")
      end
    end

    it "goes back with the German reason when the PDF is refused" do
      allow(project_results).to receive(:result_tafel_pdf).and_raise(
        Mitmachbox::ValidationError.new("x", http_status: 422, api_code: "insights_not_approved")
      )

      get pdf_path

      expect(response).to redirect_to(back_path)
      expect(flash[:alert]).to eq(I18n.t("adm.projekts.mitmachbox.errors.insights_not_approved", locale: :de))
    end
  end

  describe "Foto mit Box" do
    let(:box_image_path) { mitmachbox_result_box_image_adm_projekts_phase_path(projekt_phase) }
    let(:press_photo_path) { mitmachbox_result_press_photo_adm_projekts_phase_path(projekt_phase) }
    let(:social_graphics) do
      { "graphics" => [],
        "press" => [{ "variant" => "pressefoto", "available" => true }],
        "backdrops" => { "current" => "park",
                         "options" => [{ "key" => "marktplatz", "url" => "/a" }, { "key" => "park", "url" => "/b" },
                                       { "key" => "allee", "url" => "/c" }, { "key" => "upload", "url" => "/d" }] } }
    end

    before do
      allow(project_results).to receive_messages(social_graphics: social_graphics, social_graphic_png: "PRESSPNG")
    end

    def t_photo(key)
      I18n.t("adm.projekts.phases.mitmachbox_photo.#{key}", locale: :de)
    end

    def photo(body)
      Nokogiri::HTML(body).at_css("#mitmachbox-photo")
    end

    it "offers the picture with box and the press photo with the delivered backdrops" do
      get section_path

      block = photo(response.body)
      expect(block.text).to include(t_photo("title"), t_photo("box_image"), t_photo("box_image_hint"),
                                    t_photo("press"), t_photo("press_hint"), t_photo("backdrop"))
      expect(block.at_css("a[href='#{box_image_path}']")["data-turbo"]).to eq("false")

      radios = block.css("input[type=radio][name=backdrop]")
      expect(radios.map { |radio| radio["value"] }).to eq(%w[marktplatz park allee])
      expect(radios.select { |radio| radio["checked"] }.map { |radio| radio["value"] }).to eq(["park"])
      labels = radios.map { |radio| block.at_css("label[for='#{radio['id']}']").text.strip }
      expect(labels).to eq(["Marktplatz", "Park", "allee"])
    end

    context "on a Dauertafel" do
      let(:tafel_source) { "foil" }

      it "offers no picture with box" do
        get section_path

        expect(photo(response.body).text).not_to include(t_photo("box_image"))
        expect(photo(response.body).text).to include(t_photo("press"))
      end
    end

    it "shows the platform's reason, escaped, while the press photo cannot be made" do
      allow(project_results).to receive(:social_graphics).and_return(
        social_graphics.merge("press" => [{ "variant" => "pressefoto", "available" => false,
                                            "message" => "<b>Erst die Tafel fertigstellen.</b>" }])
      )

      get section_path

      expect(response.body).not_to include("<b>Erst die Tafel")
      expect(photo(response.body).text).to include("<b>Erst die Tafel fertigstellen.</b>")
      expect(photo(response.body).text).not_to include(t_photo("press"))
    end

    it "leaves no block while the board is unavailable" do
      allow(project_results).to receive(:result_tafel).and_return("available" => false, "limits" => limits)

      get section_path

      expect(photo(response.body)).to be_nil
      expect(project_results).not_to have_received(:social_graphics)
    end

    it "downloads the picture with box" do
      allow_any_instance_of(Projekt).to receive(:title).and_return("Spielplatz Süd")
      travel_to(Time.zone.parse("2026-12-04 10:00")) { get box_image_path }

      expect(response.media_type).to eq("image/png")
      expect(response.body).to eq("RESULTPNG")
      expect(response.headers["Content-Disposition"])
        .to include("attachment", "bild-mit-box-spielplatz-sued-2026-12-04.png")
    end

    it "downloads the press photo with a delivered backdrop" do
      allow_any_instance_of(Projekt).to receive(:title).and_return("Spielplatz Süd")
      travel_to(Time.zone.parse("2026-12-04 23:30 UTC")) do
        get press_photo_path, params: { backdrop: "park" }
      end

      expect(project_results).to have_received(:social_graphic_png).with(3, "pressefoto", backdrop: "park")
      expect(response.body).to eq("PRESSPNG")
      # German date: half past eleven UTC is already the next day in Berlin.
      expect(response.headers["Content-Disposition"])
        .to include("attachment", "pressefoto-spielplatz-sued-2026-12-05.png")
    end

    it "drops the upload and unknown backdrops" do
      get press_photo_path, params: { backdrop: "upload" }
      get press_photo_path, params: { backdrop: "evil" }
      get press_photo_path, params: { backdrop: { a: 1 } }

      expect(project_results).to have_received(:social_graphic_png).with(3, "pressefoto", backdrop: nil).exactly(3).times
    end

    it "goes back with the German reason when a passage names a box location" do
      allow(project_results).to receive(:social_graphic_png).and_raise(
        Mitmachbox::ValidationError.new("x", http_status: 422, api_code: "social_graphic_mentions_location",
                                             details: { "passages" => ["am Rathaus"] })
      )

      get press_photo_path

      expect(response).to redirect_to(back_path)
      expect(flash[:alert]).to include("„am Rathaus“")
    end

    it "goes back with the German reason when the picture cannot be made" do
      allow(project_results).to receive(:result_tafel_png).and_raise(
        Mitmachbox::ApiError.new("x", http_status: 503, api_code: "image_unavailable")
      )
      allow(project_results).to receive(:social_graphic_png).and_raise(
        Mitmachbox::ApiError.new("x", http_status: 503, api_code: "graphic_unavailable")
      )
      get box_image_path
      expect(response).to redirect_to(back_path)
      expect(flash[:alert]).to eq(I18n.t("adm.projekts.mitmachbox.errors.file_unavailable", locale: :de))

      get press_photo_path
      expect(flash[:alert]).to eq(I18n.t("adm.projekts.mitmachbox.errors.graphic_unavailable", locale: :de))
    end
  end

  describe "rights" do
    let(:manager) { create(:projekt_manager) }

    before do
      create(:projekt_manager_assignment, :moderate, projekt: projekt, projekt_manager: manager)
      login_as(manager.user)
    end

    it "refuses every action without the right to update the phase" do
      requests = [
        -> { patch save_path, params: { result_tafel: { headline: "x" } } },
        -> { patch sources_path, params: { survey_ids: %w[7] } },
        -> { get preview_path },
        -> { get pdf_path },
        -> { get mitmachbox_result_box_image_adm_projekts_phase_path(projekt_phase) },
        -> { get mitmachbox_result_press_photo_adm_projekts_phase_path(projekt_phase) }
      ]

      requests.each do |request|
        instance_exec(&request)
        expect(response).to have_http_status(:redirect)
        expect(response.media_type).not_to start_with("image/")
      end

      %i[update_result_tafel update_sources result_tafel_png result_tafel_pdf social_graphic_png].each do |call|
        expect(project_results).not_to have_received(call)
      end
    end
  end
end

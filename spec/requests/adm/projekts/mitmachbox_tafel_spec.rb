require "rails_helper"

# The Tafel tab of a Mitmachbox phase: the printed project board is designed on
# the Mitmachbox platform; Consul edits texts, style, colours and pictures,
# proxies the preview image and the print PDFs and shows what the platform says
# is still wrong.
describe "Adm Mitmachbox Tafel tab", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:survey) { { "id" => 7, "title" => "Umfrage", "state" => "open", "project" => { "id" => 3 } } }

  let(:style_keys) { %w[amtlich klar elegant foto hintergrundbild karte frage freundlich gespraech plakativ verspielt jugend] }
  let(:style_directions) do
    style_keys.map { |key| { "key" => key, "label" => "Stil #{key}", "description" => "Beschreibung #{key}" } }
  end
  let(:content) do
    { "platform_header" => "Stadt Beispiel", "headline" => "Neuer Marktplatz",
      "thema" => "Wir fragen, wie der Platz aussehen soll.", "leitfragen" => ["Was fehlt Ihnen?"],
      "online_hinweis" => "Online mitmachen", "printed_url" => "beispiel.de/markt", "dauer_minuten" => 5 }
  end
  let(:assets) do
    [{ "id" => 11, "filename" => "logo.png", "url" => "/media/11", "width" => 200, "height" => 80 },
     { "id" => 12, "filename" => "kopfbild.jpg", "url" => "/media/12", "width" => 1600, "height" => 900 }]
  end
  let(:tafel_source) { "design" }
  let(:project_extras) { {} }
  let(:project) do
    { "id" => 3, "content" => content,
      "content_limits" => { "platform_header" => 40, "headline" => 45, "leitfragen" => 2, "leitfrage" => 90,
                            "thema" => 320, "online_hinweis" => 180, "printed_url" => 60 },
      "design" => { "template" => "elegant", "logo_asset_id" => 11, "image_asset_id" => 12 },
      "brand_colors" => { "primary" => "#005a9c", "secondary" => "#ffcc00" },
      "style_direction" => "elegant", "style_directions" => style_directions,
      "assets" => assets, "tafel_source" => tafel_source, "foil_source" => "generated",
      "design_errors" => [], "print_warnings" => [], "updated_at" => "2026-11-10T09:30:00Z" }.merge(project_extras)
  end

  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys, find: survey) }
  let(:projects) do
    instance_double(Mitmachbox::Resources::Projects,
                    find: project, update: project, upload_asset: project, delete_asset: project,
                    tafel_png: "PNGBYTES", foil_png: "FOILPNG",
                    tafel_pdf: "%PDF tafel", foil_pdf: "%PDF folie",
                    tafel_template_pdf: "%PDF vorlage", foil_template_pdf: "%PDF folienvorlage")
  end
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys, projects: projects) }
  let(:configured) { true }

  let(:tab_path) { mitmachbox_tafel_adm_projekts_phase_path(projekt_phase) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(configured)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    allow(Mitmachbox::TafelDefaults).to receive(:call).and_return(:skipped)
    login_as(admin)
  end

  def tab
    get tab_path
    Capybara.string(response.body)
  end

  def t_tafel(key, **options)
    I18n.t("adm.projekts.phases.mitmachbox_tafel.#{key}", locale: :de, **options)
  end

  def t_err(key)
    I18n.t("adm.projekts.mitmachbox.errors.#{key}", locale: :de)
  end

  def platform_error(code, message = "Plattform-Text", klass: Mitmachbox::ValidationError, details: nil)
    klass.new(api_code: code, api_message: message, http_status: 422, details: details)
  end

  def updated_with
    received = nil
    expect(projects).to have_received(:update) { |_id, attributes| received = attributes }
    received
  end

  describe "phase tabs" do
    it "names the tab Tafel and puts it after Boxen & Zeitplan" do
      expect(I18n.t("adm.projekts.phases.projekt_phase.mitmachbox_tafel", locale: :de)).to eq "Tafel"

      actions = projekt_phase.admin_nav_bar_items
      expect(actions.index("mitmachbox_tafel")).to eq actions.index("mitmachbox_deployments") + 1
    end

    it "links the tab from every Mitmachbox tab" do
      page = tab

      expect(page).to have_link("Tafel", href: tab_path)
    end
  end

  describe "defaults" do
    it "applies the defaults once and says so, then loads the project again" do
      allow(Mitmachbox::TafelDefaults).to receive(:call).and_return(:applied, :skipped)

      first = tab
      expect(first).to have_text(t_tafel("defaults_applied"))
      expect(Mitmachbox::TafelDefaults).to have_received(:call)
        .with(projekt_phase: projekt_phase, project: project, client: client)
      expect(projects).to have_received(:find).with(3).twice

      second = tab
      expect(second).not_to have_text(t_tafel("defaults_applied"))
      expect(Mitmachbox::TafelDefaults).to have_received(:call).twice
    end

    it "still shows the tab when the platform refuses the defaults" do
      allow(Mitmachbox::TafelDefaults).to receive(:call).and_raise(platform_error("invalid_design"))

      page = tab

      expect(response).to have_http_status(:ok)
      expect(page).to have_field("content[headline]", with: "Neuer Marktplatz")
      expect(page).not_to have_text(t_tafel("defaults_applied"))
    end
  end

  describe "design form" do
    it "shows the texts with the platform's limits in the counters" do
      page = tab

      expect(page).to have_field("content[platform_header]", with: "Stadt Beispiel")
      expect(page).to have_text(t_tafel("fields.counter", count: 14, max: 40))
      expect(page).to have_text(t_tafel("fields.counter", count: 16, max: 45))
      expect(page).to have_text(t_tafel("fields.counter", count: 40, max: 320))
      expect(page).to have_text(t_tafel("fields.counter", count: 16, max: 90))
      expect(page).to have_field("content[dauer_minuten]", with: "5")
    end

    it "labels the fields with the German copy" do
      page = tab

      %w[platform_header headline thema leitfragen online_hinweis printed_url dauer_minuten].each do |key|
        expect(page).to have_text(t_tafel("fields.#{key}"))
      end
      expect(t_tafel("fields.leitfragen")).to eq "Leitfragen (höchstens 2)"
    end

    it "offers two leitfragen fields, filled from the board" do
      page = tab

      expect(page).to have_field("content[leitfragen][]", with: "Was fehlt Ihnen?")
      expect(page).to have_css("input[name='content[leitfragen][]']", count: 2)
    end

    it "offers the twelve styles as cards, the current one checked" do
      page = tab

      expect(page).to have_css("input[name='style_direction']", count: 12)
      expect(page).to have_checked_field("Stil elegant")
      expect(page).to have_text("Beschreibung amtlich")
    end

    it "offers the colours" do
      page = tab

      expect(page).to have_field("brand_colors[primary]", with: "#005a9c")
      expect(page).to have_field("brand_colors[secondary]", with: "#ffcc00")
      expect(page).to have_text(t_tafel("colors.primary"))
      expect(page).to have_text(t_tafel("colors.secondary"))
    end

    it "offers the assets as logo and picture choices and an upload" do
      page = tab

      expect(page).to have_select("design[logo_asset_id]", selected: "logo.png",
                                                           with_options: ["logo.png", "kopfbild.jpg", t_tafel("assets.none")])
      expect(page).to have_select("design[image_asset_id]", selected: "kopfbild.jpg")
      expect(page).to have_field("file", type: "file")
      expect(page).to have_css("button", text: t_tafel("assets.upload"))
      expect(page).to have_css("button", text: t_tafel("assets.remove"), count: 2)
    end

    it "names the styles without a picture slot" do
      page = tab

      expect(page).to have_text(t_tafel("assets.no_image_slot"))
      %w[elegant amtlich foto freundlich verspielt hintergrundbild].each do |key|
        expect(page).to have_css("input[name='style_direction'][value='#{key}'][data-picture='true']")
      end
      expect(page).to have_css("input[name='style_direction'][value='klar'][data-picture='false']")
    end

    it "submits without Turbo, as the platform may answer with the rendered page" do
      page = tab

      expect(page).to have_css("form[data-turbo='false'][action='#{mitmachbox_tafel_design_adm_projekts_phase_path(projekt_phase)}']")
    end
  end

  describe "saving" do
    let(:path) { mitmachbox_tafel_design_adm_projekts_phase_path(projekt_phase) }
    let(:params) do
      { content: { platform_header: "Stadt Beispiel", headline: "Neuer Platz", thema: "Thema", leitfragen: ["Eins?", "", "Zwei?"],
                   online_hinweis: "", printed_url: "beispiel.de", dauer_minuten: "7" },
        style_direction: "elegant", brand_colors: { primary: "#112233", secondary: "" },
        design: { logo_asset_id: "11", image_asset_id: "12" },
        tafel_source: "upload", name: "Hack", foil_source: "upload" }
    end

    it "sends only the keys the integration may change and redirects with Gespeichert." do
      patch path, params: params

      attributes = updated_with
      expect(attributes.keys.map(&:to_s)).to all(be_in(Mitmachbox::Resources::Projects::UPDATABLE_KEYS))
      expect(attributes.keys.map(&:to_s)).not_to include("tafel_source", "foil_source", "name")
      expect(attributes[:content]).to eq(
        platform_header: "Stadt Beispiel", headline: "Neuer Platz", thema: "Thema", leitfragen: ["Eins?", "Zwei?"],
        online_hinweis: "", printed_url: "beispiel.de", dauer_minuten: 7
      )
      expect(attributes[:design]).to eq(template: "elegant", logo_asset_id: 11, image_asset_id: 12)
      expect(attributes[:style_direction]).to eq "elegant"
      expect(attributes[:brand_colors]).to eq(primary: "#112233")
      expect(response).to redirect_to(tab_path)
      expect(flash[:notice]).to eq "Gespeichert."
    end

    it "sends the second colour when it is given" do
      patch path, params: params.deep_merge(brand_colors: { secondary: "#aabbcc" })

      expect(updated_with[:brand_colors]).to eq(primary: "#112233", secondary: "#aabbcc")
    end

    it "sends no picture for a style without a picture slot" do
      patch path, params: params.merge(style_direction: "klar")

      expect(updated_with[:design]).to eq(template: "klar", logo_asset_id: 11)
      expect(updated_with[:style_direction]).to eq "klar"
    end

    it "clears a logo or picture set to none" do
      patch path, params: params.merge(design: { logo_asset_id: "", image_asset_id: "" })

      expect(updated_with[:design]).to eq(template: "elegant")
    end

    it "keeps the logo strip the platform holds" do
      project_extras = { "design" => { "template" => "elegant", "strip_logo_asset_ids" => [11, 12] } }
      allow(projects).to receive(:find).and_return(project.merge(project_extras))

      patch path, params: params.merge(design: {})

      expect(updated_with[:design]).to eq(template: "elegant", strip_logo_asset_ids: [11, 12])
    end

    it "sends a duration that is no number as typed, for the platform to refuse" do
      patch path, params: params.deep_merge(content: { dauer_minuten: "viel" })

      expect(updated_with[:content][:dauer_minuten]).to eq "viel"
    end

    it "sends an empty duration as nil, which clears it" do
      patch path, params: params.deep_merge(content: { dauer_minuten: "" })

      expect(updated_with[:content][:dauer_minuten]).to be_nil
    end

    it "refuses an unknown style without a request" do
      patch path, params: params.merge(style_direction: "nope")

      expect(projects).not_to have_received(:update)
      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq t_err("generic")
    end

    it "keeps the typed values when the platform answers 422, and lists its reasons" do
      error = platform_error("invalid_content", "Der Inhalt ist nicht gültig",
                             details: { "errors" => ["Überschrift darf höchstens 45 Zeichen lang sein."] })
      allow(projects).to receive(:update).and_raise(error)

      patch path, params: params.deep_merge(content: { headline: "Ein viel zu langer Titel für diese Tafel, der nicht passt" },
                                            style_direction: "klar", brand_colors: { primary: "#112233" })

      page = Capybara.string(response.body)
      expect(response).to have_http_status(:ok)
      expect(page).to have_field("content[headline]", with: "Ein viel zu langer Titel für diese Tafel, der nicht passt")
      expect(page).to have_field("content[leitfragen][]", with: "Zwei?")
      expect(page).to have_field("brand_colors[primary]", with: "#112233")
      expect(page).to have_checked_field("Stil klar")
      expect(page).to have_text("Überschrift darf höchstens 45 Zeichen lang sein.")
      expect(page).to have_css("form[data-turbo='false']")
    end

    it "explains an unknown platform refusal without leaking the code" do
      allow(projects).to receive(:update).and_raise(platform_error("invalid_brand_colors", "Hauptfarbe fehlt"))

      patch path, params: params

      expect(response.body).to include("Hauptfarbe fehlt")
    end

    it "shows the board-specific text for a board of another project" do
      allow(projects).to receive(:update).and_raise(
        platform_error("foreign_project", "foreign", klass: Mitmachbox::ForbiddenError)
      )

      patch path, params: params

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq "Die Tafel gehört auf der Mitmachbox-Plattform zu einem anderen Projekt."
      expect(I18n.t("adm.projekts.mitmachbox.errors.tafel_foreign_project", locale: :en))
        .to eq "On the Mitmachbox platform this board belongs to another project."
    end

    it "redirects with the error text when the platform is unreachable" do
      allow(projects).to receive(:update).and_raise(Mitmachbox::ConnectionError, "down")

      patch path, params: params

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq t_err("connection")
    end
  end

  describe "source choice" do
    let(:path) { mitmachbox_tafel_source_adm_projekts_phase_path(projekt_phase) }

    it "lists the three sources, the current one checked" do
      page = tab

      expect(page).to have_checked_field(t_tafel("source.design"))
      expect(page).to have_field(t_tafel("source.upload"), checked: false)
      expect(page).to have_field(t_tafel("source.foil"), checked: false)
      expect(page).to have_css("form[action='#{path}']")
    end

    it "saves the choice" do
      patch path, params: { tafel_source: "upload" }

      expect(projects).to have_received(:update).with(3, tafel_source: "upload")
      expect(response).to redirect_to(tab_path)
      expect(flash[:notice]).to eq "Gespeichert."
    end

    it "shows the platform's refusal of the foil without a Dauertafel and changes nothing" do
      allow(projects).to receive(:update).and_raise(platform_error("dauertafel_missing"))

      patch path, params: { tafel_source: "foil" }

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq t_err("dauertafel_missing")
    end

    it "refuses another value without a request" do
      patch path, params: { tafel_source: "print" }

      expect(projects).not_to have_received(:update)
      expect(flash[:alert]).to eq t_err("generic")
    end

    context "when the board is an upload" do
      let(:tafel_source) { "upload" }

      it "keeps the preview and the downloads but not the design form" do
        page = tab

        expect(page).to have_checked_field(t_tafel("source.upload"))
        expect(page).not_to have_field("content[headline]")
        expect(page).to have_css("img[src*='mitmachbox_tafel_preview']")
        expect(page).to have_css("a", text: t_tafel("download.pdf"))
      end
    end

    context "when the board is a foil" do
      let(:tafel_source) { "foil" }

      it "downloads the foil files" do
        get mitmachbox_tafel_pdf_adm_projekts_phase_path(projekt_phase, kind: "foil")
        expect(projects).to have_received(:foil_pdf).with(3)
        expect(response.body).to eq "%PDF folie"
        expect(response.headers["Content-Disposition"]).to include("folie-#{projekt_phase.id}.pdf")

        get mitmachbox_tafel_template_adm_projekts_phase_path(projekt_phase, kind: "foil")
        expect(projects).to have_received(:foil_template_pdf).with(3)

        get mitmachbox_tafel_preview_adm_projekts_phase_path(projekt_phase, kind: "foil")
        expect(projects).to have_received(:foil_png).with(3)
        expect(response.body).to eq "FOILPNG"
      end
    end
  end

  describe "preview" do
    let(:path) { mitmachbox_tafel_preview_adm_projekts_phase_path(projekt_phase) }

    it "proxies the PNG inline" do
      get path

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "image/png"
      expect(response.headers["Content-Disposition"]).to start_with("inline")
      expect(response.body).to eq "PNGBYTES"
      expect(projects).to have_received(:tafel_png).with(3)
    end

    {
      "a 422 no_design" => -> { Mitmachbox::ValidationError.new(api_code: "no_design", http_status: 422) },
      "a 503 image_unavailable" => -> { Mitmachbox::ApiError.new(api_code: "image_unavailable", http_status: 503) },
      "a connection error" => -> { Mitmachbox::ConnectionError.new("down") }
    }.each do |label, build|
      it "answers 503 without a body for #{label}" do
        allow(projects).to receive(:tafel_png).and_raise(build.call)

        get path

        expect(response).to have_http_status(:service_unavailable)
        expect(response.body).to be_empty
      end
    end

    it "answers 503 for a survey that is not set up" do
      projekt_phase.update_columns(mitmachbox_survey_id: nil)

      get path

      expect(response).to have_http_status(:service_unavailable)
      expect(Mitmachbox::Client).not_to have_received(:new)
    end

    it "loads the picture once per page view, with the saved state as cache buster, and a fallback text" do
      page = tab

      image = page.find("img[src*='mitmachbox_tafel_preview']")
      expect(image[:src]).to eq "#{path}?v=#{CGI.escape('2026-11-10T09:30:00Z')}"
      expect(image[:onerror]).to be_present
      expect(page).to have_css("p[hidden]", text: t_tafel("preview.unavailable"), visible: :all)
      expect(page).to have_text(t_tafel("preview.title"))
    end

    it "does not fetch the preview while rendering the tab" do
      tab

      expect(projects).not_to have_received(:tafel_png)
    end
  end

  describe "problems" do
    let(:project_extras) do
      { "design_errors" => ["Überschrift fehlt: ohne sie lässt sich die Tafel nicht drucken."],
        "print_warnings" => ["Das Logo ist sehr klein."] }
    end

    it "lists the design errors and the print warnings" do
      page = tab

      expect(page).to have_text(t_tafel("problems.title"))
      expect(page).to have_css("li", text: "Überschrift fehlt: ohne sie lässt sich die Tafel nicht drucken.")
      expect(page).to have_css("li", text: "Das Logo ist sehr klein.")
    end

    it "shows no list for a clean board" do
      allow(projects).to receive(:find).and_return(project.merge("design_errors" => [], "print_warnings" => []))

      expect(tab).not_to have_text(t_tafel("problems.title"))
    end
  end

  describe "PDF downloads" do
    let(:pdf_path) { mitmachbox_tafel_pdf_adm_projekts_phase_path(projekt_phase) }
    let(:template_path) { mitmachbox_tafel_template_adm_projekts_phase_path(projekt_phase) }

    it "offers both downloads" do
      page = tab

      expect(page).to have_css("a[href='#{pdf_path}']", text: t_tafel("download.pdf"))
      expect(page).to have_css("a[href='#{template_path}']", text: t_tafel("download.template"))
    end

    it "proxies the board PDF as an attachment" do
      get pdf_path

      expect(response.body).to eq "%PDF tafel"
      expect(response.media_type).to eq "application/pdf"
      expect(response.headers["Content-Disposition"]).to include("attachment").and include("tafel-#{projekt_phase.id}.pdf")
      expect(projects).to have_received(:tafel_pdf).with(3)
    end

    it "proxies the agency template as an attachment" do
      get template_path

      expect(response.body).to eq "%PDF vorlage"
      expect(response.headers["Content-Disposition"]).to include("attachment").and include("vorlage-#{projekt_phase.id}.pdf")
    end

    it "redirects with the platform's reasons for a board that cannot be printed (tafel_invalid)" do
      allow(projects).to receive(:tafel_pdf).and_raise(
        platform_error("tafel_invalid", "Die Tafel kann so nicht gedruckt werden.",
                       details: { "errors" => ["Überschrift fehlt: ohne sie lässt sich die Tafel nicht drucken."] })
      )

      get pdf_path

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq ["Die Tafel kann so nicht gedruckt werden.",
                                   "Überschrift fehlt: ohne sie lässt sich die Tafel nicht drucken."]
    end

    it "redirects with the platform's message for text that does not fit (tafel_text_overflow)" do
      allow(projects).to receive(:tafel_pdf).and_raise(
        platform_error("tafel_text_overflow", "Der Text passt nicht in seinen Block.", details: { "kinds" => ["thema"] })
      )

      get pdf_path

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq "Der Text passt nicht in seinen Block."
    end

    it "shows the shared file text when the platform cannot render" do
      allow(projects).to receive(:tafel_pdf).and_raise(Mitmachbox::ApiError.new(api_code: "pdf_unavailable", http_status: 503))

      get pdf_path

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq t_err("file_unavailable")
    end

    it "shows the board-specific text for a board of another project" do
      allow(projects).to receive(:tafel_pdf).and_raise(
        Mitmachbox::ForbiddenError.new(api_code: "foreign_project", http_status: 403)
      )

      get pdf_path

      expect(flash[:alert]).to eq t_err("tafel_foreign_project")
    end
  end

  describe "pictures" do
    let(:upload_path) { mitmachbox_tafel_asset_adm_projekts_phase_path(projekt_phase) }

    def upload(content, name:, type:)
      file = Tempfile.new(["upload", File.extname(name)])
      file.binmode
      file.write(content)
      file.rewind
      Rack::Test::UploadedFile.new(file.path, type, true, original_filename: name)
    end

    it "uploads a logo or picture to the platform" do
      sent = nil
      allow(projects).to receive(:upload_asset) do |id, io:, filename:, content_type:|
        sent = { id: id, bytes: io.read, filename: filename, content_type: content_type }
        project
      end

      post upload_path, params: { file: upload("PNGDATA", name: "neu.png", type: "image/png") }

      expect(sent).to eq(id: 3, bytes: "PNGDATA", filename: "neu.png", content_type: "image/png")
      expect(response).to redirect_to(tab_path)
      expect(flash[:notice]).to eq t_tafel("assets.uploaded")
    end

    it "accepts jpeg and svg" do
      post upload_path, params: { file: upload("<svg/>", name: "logo.svg", type: "image/svg+xml") }
      post upload_path, params: { file: upload("JPG", name: "bild.jpeg", type: "image/jpeg") }

      expect(projects).to have_received(:upload_asset).twice
    end

    it "rejects a file over 10 MB without a request" do
      post upload_path, params: { file: upload("x" * (10.megabytes + 1), name: "gross.png", type: "image/png") }

      expect(projects).not_to have_received(:upload_asset)
      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq t_tafel("assets.too_large")
    end

    it "rejects another file type without a request" do
      post upload_path, params: { file: upload("%PDF", name: "tafel.pdf", type: "application/pdf") }

      expect(projects).not_to have_received(:upload_asset)
      expect(flash[:alert]).to eq t_tafel("assets.wrong_type")
    end

    it "asks for a file when none was sent" do
      post upload_path

      expect(projects).not_to have_received(:upload_asset)
      expect(flash[:alert]).to eq t_tafel("assets.wrong_type")
    end

    it "shows the platform's refusal of a picture" do
      allow(projects).to receive(:upload_asset).and_raise(platform_error("invalid_file", "Das Bild ist kaputt."))

      post upload_path, params: { file: upload("PNGDATA", name: "neu.png", type: "image/png") }

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq "Das Bild ist kaputt."
    end

    it "removes a picture" do
      delete upload_path, params: { asset_id: "11" }

      expect(projects).to have_received(:delete_asset).with(3, "11")
      expect(response).to redirect_to(tab_path)
      expect(flash[:notice]).to eq t_tafel("assets.removed")
    end
  end

  describe "finished board or foil" do
    let(:upload_path) { mitmachbox_tafel_upload_adm_projekts_phase_path(projekt_phase) }
    let(:report) do
      { "filename" => "agentur-tafel.pdf", "byte_size" => 2_411_520, "warnings" => ["Keine Schnittmarken gefunden."],
        "converted" => true, "bleed" => true, "qr_targets" => ["https://mmb.example/abc", "https://beispiel.de/markt"],
        "preview_url" => "/media/99", "checked_at" => "2026-11-10T09:00:00Z" }
    end
    let(:tafel_upload) { report }
    let(:project_extras) { { "tafel_upload" => tafel_upload } }

    def pdf_upload(content = "%PDF-1.4 data", name: "tafel.pdf", type: "application/pdf")
      file = Tempfile.new(["upload", File.extname(name)])
      file.binmode
      file.write(content)
      file.rewind
      Rack::Test::UploadedFile.new(file.path, type, true, original_filename: name)
    end

    context "when the board is an upload" do
      let(:tafel_source) { "upload" }

      it "shows the check report with file, size, bleed, CMYK, QR targets and warnings as a list" do
        page = tab

        expect(page).to have_text(t_tafel("upload.report_title"))
        expect(page).to have_text("agentur-tafel.pdf")
        expect(page).to have_text(ActiveSupport::NumberHelper.number_to_human_size(2_411_520, locale: :de))
        expect(page).to have_text(t_tafel("upload.bleed_yes"))
        expect(page).not_to have_text(t_tafel("upload.bleed_no"))
        expect(page).to have_text(t_tafel("upload.converted"))
        expect(page).to have_text(t_tafel("upload.qr", targets: "https://mmb.example/abc, https://beispiel.de/markt"))
        expect(page).to have_css("li", text: "Keine Schnittmarken gefunden.")
      end

      it "offers the file field, the check button, the removal and the agency template" do
        page = tab

        expect(page).to have_field(t_tafel("upload.file"), type: "file")
        expect(page).to have_css("input[type=file][accept*='pdf']")
        expect(page).to have_css("form[action='#{upload_path}'] button", text: t_tafel("upload.submit"))
        expect(page).to have_css("form[action='#{upload_path}'] button", text: t_tafel("upload.remove"))
        expect(page).to have_css("a", text: t_tafel("download.template"))
        expect(page).to have_css("img[src*='mitmachbox_tafel_preview']")
      end

      context "with a result without bleed, CMYK conversion, QR code and warnings" do
        let(:tafel_upload) { report.merge("bleed" => false, "converted" => false, "qr_targets" => [], "warnings" => []) }

        it "shows the report, not an error" do
          page = tab

          expect(page).to have_text(t_tafel("upload.bleed_no"))
          expect(page).not_to have_text(t_tafel("upload.bleed_yes"))
          expect(page).not_to have_text(t_tafel("upload.converted"))
          expect(page).to have_text(t_tafel("upload.no_qr"))
          expect(page).not_to have_css("[role=alert]")
        end
      end

      context "without a stored file" do
        let(:tafel_upload) { nil }

        it "shows no report" do
          page = tab

          expect(page).not_to have_text(t_tafel("upload.report_title"))
          expect(page).to have_field(t_tafel("upload.file"), type: "file")
        end
      end
    end

    context "when the board is designed" do
      let(:tafel_upload) { nil }

      it "still offers the upload, since the platform only switches to it with a file" do
        page = tab

        expect(page).to have_field(t_tafel("upload.file"), type: "file")
        expect(page).to have_field("content[headline]")
      end
    end

    it "forwards the PDF through upload_tafel" do
      sent = nil
      allow(projects).to receive(:upload_tafel) do |id, io:, filename:|
        sent = { id: id, bytes: io.read, filename: filename }
        project
      end

      post upload_path, params: { file: pdf_upload("%PDF-1.4 tafel", name: "agentur.pdf") }

      expect(sent).to eq(id: 3, bytes: "%PDF-1.4 tafel", filename: "agentur.pdf")
      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to be_blank
    end

    context "when the platform refuses the format" do
      let(:tafel_source) { "upload" }

      it "shows the message and leaves the previous report on the tab" do
        allow(projects).to receive(:upload_tafel).and_raise(platform_error("tafel_format"))

        post upload_path, params: { file: pdf_upload }

        expect(response).to redirect_to(tab_path)
        expect(flash[:alert]).to eq t_err("tafel_format")

        follow_redirect!
        page = Capybara.string(response.body)
        expect(page).to have_text(t_err("tafel_format"))
        expect(page).to have_text("agentur-tafel.pdf")
        expect(page).to have_text(t_tafel("upload.report_title"))
      end
    end

    it "shows the platform's reason for an invalid file" do
      allow(projects).to receive(:upload_tafel).and_raise(platform_error("invalid_file", "Die PDF ist beschädigt."))

      post upload_path, params: { file: pdf_upload }

      expect(flash[:alert]).to eq "Die PDF ist beschädigt."
    end

    it "asks to try again while the platform checks another file" do
      allow(projects).to receive(:upload_tafel)
        .and_raise(platform_error("upload_busy", "busy", klass: Mitmachbox::ApiError))

      post upload_path, params: { file: pdf_upload }

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq t_err("upload_busy")
    end

    it "refuses a file over 50 MB without a request" do
      allow(projects).to receive(:upload_tafel)

      post upload_path, params: { file: pdf_upload("x" * (50.megabytes + 1)) }

      expect(projects).not_to have_received(:upload_tafel)
      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq t_tafel("upload.too_big")
    end

    it "accepts a file of exactly 50 MB" do
      allow(projects).to receive(:upload_tafel).and_return(project)

      post upload_path, params: { file: pdf_upload("x" * 50.megabytes) }

      expect(projects).to have_received(:upload_tafel)
    end

    it "refuses another file type without a request" do
      allow(projects).to receive(:upload_tafel)

      post upload_path, params: { file: pdf_upload("PNG", name: "tafel.png", type: "image/png") }

      expect(projects).not_to have_received(:upload_tafel)
      expect(flash[:alert]).to eq t_tafel("upload.wrong_type")
    end

    it "asks for a file when none was sent" do
      allow(projects).to receive(:upload_tafel)

      post upload_path

      expect(projects).not_to have_received(:upload_tafel)
      expect(flash[:alert]).to eq t_tafel("upload.wrong_type")
    end

    it "removes the upload, which puts the board back to the design" do
      allow(projects).to receive(:delete_tafel_upload).and_return(project)

      delete upload_path

      expect(projects).to have_received(:delete_tafel_upload).with(3)
      expect(response).to redirect_to(tab_path)
      expect(flash[:notice]).to eq "Gespeichert."
    end

    it "shows the platform's refusal of the removal" do
      allow(projects).to receive(:delete_tafel_upload).and_raise(platform_error("project_archived"))

      delete upload_path

      expect(flash[:alert]).to eq t_err("project_archived")
    end

    it "redirects an upload without a survey to the overview" do
      allow(projects).to receive(:upload_tafel)
      projekt_phase.update_columns(mitmachbox_survey_id: nil)

      post upload_path, params: { file: pdf_upload }

      expect(projects).not_to have_received(:upload_tafel)
      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
    end

    describe "foil" do
      let(:tafel_source) { "foil" }
      let(:foil_source) { "generated" }
      let(:project_extras) do
        { "foil_source" => foil_source, "foil_upload" => report.merge("filename" => "folie.pdf", "warnings" => []) }
      end

      it "offers to generate the foil or to upload an own one, the current one checked" do
        page = tab

        expect(page).to have_checked_field(t_tafel("foil.generated"))
        expect(page).to have_field(t_tafel("foil.upload"), checked: false)
        expect(page).to have_css("a", text: t_tafel("download.foil_pdf"))
      end

      it "offers the foil upload with a kind marker" do
        page = tab

        expect(page).to have_css("form[action='#{upload_path}'] input[name=kind][value=foil]", visible: :all)
        expect(page).to have_field(t_tafel("upload.file"), type: "file")
      end

      context "when the foil is an upload" do
        let(:foil_source) { "upload" }

        it "shows the foil's report and the foil preview" do
          page = tab

          expect(page).to have_checked_field(t_tafel("foil.upload"))
          expect(page).to have_text(t_tafel("upload.report_title"))
          expect(page).to have_text("folie.pdf")
          expect(page).to have_css("img[src*='kind=foil']")
        end
      end

      it "switches between the generated and the uploaded foil" do
        patch mitmachbox_tafel_source_adm_projekts_phase_path(projekt_phase), params: { foil_source: "upload" }

        expect(projects).to have_received(:update).with(3, foil_source: "upload")
        expect(response).to redirect_to(tab_path)
        expect(flash[:notice]).to eq "Gespeichert."
      end

      it "refuses another foil source without a request" do
        patch mitmachbox_tafel_source_adm_projekts_phase_path(projekt_phase), params: { foil_source: "print" }

        expect(projects).not_to have_received(:update)
        expect(flash[:alert]).to eq t_err("generic")
      end

      it "uploads the foil through upload_foil" do
        sent = nil
        allow(projects).to receive(:upload_foil) do |id, io:, filename:|
          sent = { id: id, bytes: io.read, filename: filename }
          project
        end
        allow(projects).to receive(:upload_tafel)

        post upload_path, params: { kind: "foil", file: pdf_upload("%PDF-1.4 folie", name: "folie.pdf") }

        expect(sent).to eq(id: 3, bytes: "%PDF-1.4 folie", filename: "folie.pdf")
        expect(projects).not_to have_received(:upload_tafel)
        expect(response).to redirect_to(tab_path)
      end

      it "refuses an oversized foil without a request" do
        allow(projects).to receive(:upload_foil)

        post upload_path, params: { kind: "foil", file: pdf_upload("x" * (50.megabytes + 1)) }

        expect(projects).not_to have_received(:upload_foil)
        expect(flash[:alert]).to eq t_tafel("upload.too_big")
      end

      it "removes the foil upload through delete_foil_upload" do
        allow(projects).to receive(:delete_foil_upload).and_return(project)
        allow(projects).to receive(:delete_tafel_upload)

        delete upload_path, params: { kind: "foil" }

        expect(projects).to have_received(:delete_foil_upload).with(3)
        expect(projects).not_to have_received(:delete_tafel_upload)
        expect(flash[:notice]).to eq "Gespeichert."
      end
    end
  end

  describe "texts drafted by the Consul AI" do
    let(:draft_path) { mitmachbox_tafel_draft_adm_projekts_phase_path(projekt_phase) }
    let(:ai_available) { true }
    let(:survey) do
      { "id" => 7, "title" => "Umfrage", "state" => "open", "project" => { "id" => 3 },
        "current_version" => { "id" => 5 }, "draft_version" => { "id" => 6 } }
    end
    let(:versions) do
      instance_double(Mitmachbox::Resources::Versions, find: {
        "id" => 5, "questions" => [
          { "id" => 2, "position" => 2, "prompt" => "Was soll sich ändern?" },
          { "id" => 1, "position" => 1, "prompt" => "Wie oft kommen Sie her?" }
        ]
      })
    end
    let(:client) { instance_double(Mitmachbox::Client, surveys: surveys, projects: projects, versions: versions) }
    let(:drafted) do
      Mitmachbox::DraftTafelTexts::Result.new(
        { "platform_header" => "Stadt Entwurf", "headline" => "Entwurf Überschrift", "thema" => "Entwurf Thema.",
          "leitfragen" => ["Entwurf Frage?"], "online_hinweis" => "Entwurf online.", "dauer_minuten" => 2 },
        "klar"
      )
    end

    before do
      allow(Ai::Settings).to receive(:ai_available?).and_return(ai_available)
      allow(Mitmachbox::DraftTafelTexts).to receive(:call).and_return(drafted)
    end

    context "without the Consul AI" do
      let(:ai_available) { false }

      it "shows no button and refuses the action without asking the AI" do
        expect(tab).not_to have_css("button", text: t_tafel("draft.button"))

        post draft_path

        expect(response).to redirect_to(tab_path)
        expect(Mitmachbox::DraftTafelTexts).not_to have_received(:call)
        expect(projects).not_to have_received(:update)
      end
    end

    it "shows the button in a form without Turbo" do
      page = tab

      expect(t_tafel("draft.button")).to eq "Texte mit KI entwerfen"
      expect(page).to have_css("form[data-turbo='false'][method='post'][action='#{draft_path}']")
      expect(page).to have_css("button", text: t_tafel("draft.button"))
    end

    it "offers the button only for a board that is designed here" do
      allow(projects).to receive(:find).and_return(project.merge("tafel_source" => "upload"))

      expect(tab).not_to have_css("button", text: t_tafel("draft.button"))
    end

    it "fills the form with the draft without saving anything" do
      post draft_path

      expect(response).to have_http_status(:ok)
      page = Capybara.string(response.body)
      expect(page).to have_text("Entwurf eingesetzt. Bitte prüfen und speichern.")
      expect(page).to have_field("content[platform_header]", with: "Stadt Entwurf")
      expect(page).to have_field("content[headline]", with: "Entwurf Überschrift")
      expect(page).to have_field("content[thema]", with: "Entwurf Thema.")
      expect(page).to have_field("content[online_hinweis]", with: "Entwurf online.")
      expect(page).to have_field("content[dauer_minuten]", with: "2")
      expect(page).to have_field("content[leitfragen][]", with: "Entwurf Frage?")
      expect(page).to have_css("input[name='content[leitfragen][]']", count: 2)
      expect(page).to have_checked_field("Stil klar")
      expect(projects).not_to have_received(:update)
    end

    it "keeps what the AI does not draft: address, colours, logo and picture" do
      post draft_path

      page = Capybara.string(response.body)
      expect(page).to have_field("content[printed_url]", with: "beispiel.de/markt")
      expect(page).to have_field("brand_colors[primary]", with: "#005a9c")
      expect(page).to have_select("design[logo_asset_id]", selected: "logo.png")
    end

    it "follows the picture toggle: a style without a picture slot hides the picture field" do
      post draft_path

      page = Capybara.string(response.body)
      expect(page).to have_css("[data-adm--mitmachbox-tafel-target='pictureField'][hidden]", visible: :all)
      expect(page).not_to have_css("[data-adm--mitmachbox-tafel-target='noPicture'][hidden]", visible: :all)
    end

    it "keeps the picture field for a style with a picture slot" do
      allow(Mitmachbox::DraftTafelTexts).to receive(:call).and_return(
        Mitmachbox::DraftTafelTexts::Result.new(drafted.content, "freundlich")
      )

      post draft_path

      page = Capybara.string(response.body)
      expect(page).to have_checked_field("Stil freundlich")
      expect(page).not_to have_css("[data-adm--mitmachbox-tafel-target='pictureField'][hidden]", visible: :all)
    end

    it "hands the AI the limits of the project and the German questions of the current version in order" do
      post draft_path

      expect(versions).to have_received(:find).with(7, 5)
      expect(Mitmachbox::DraftTafelTexts).to have_received(:call).with(
        projekt_phase: projekt_phase, limits: project["content_limits"],
        questions: ["Wie oft kommen Sie her?", "Was soll sich ändern?"]
      )
    end

    it "takes the draft when the survey has no current version" do
      allow(surveys).to receive(:find).and_return(survey.except("current_version"))

      post draft_path

      expect(versions).to have_received(:find).with(7, 6)
    end

    it "keeps the style of the board when the platform does not offer the drafted one" do
      allow(Mitmachbox::DraftTafelTexts).to receive(:call).and_return(
        Mitmachbox::DraftTafelTexts::Result.new(drafted.content, "jugend")
      )
      allow(projects).to receive(:find).and_return(
        project.merge("style_directions" => style_directions.reject { |direction| direction["key"] == "jugend" })
      )

      post draft_path

      expect(Capybara.string(response.body)).to have_checked_field("Stil elegant")
    end

    it "says the AI is unreachable and leaves the board alone" do
      allow(Mitmachbox::DraftTafelTexts).to receive(:call).and_raise(Mitmachbox::DraftTafelTexts::Unavailable, "down")

      post draft_path
      follow_redirect!

      expect(response.body).to include("Die KI ist gerade nicht erreichbar. Bitte später noch einmal versuchen.")
      expect(projects).not_to have_received(:update)
    end

    it "shows a platform failure as a message" do
      allow(projects).to receive(:find).and_raise(Mitmachbox::ForbiddenError.new(api_code: "foreign_project", http_status: 403))

      post draft_path
      follow_redirect!

      expect(response.body).to include(t_err("tafel_foreign_project"))
      expect(Mitmachbox::DraftTafelTexts).not_to have_received(:call)
    end
  end

  describe "shared hint" do
    it "shows with two Mitmachbox phases in the project" do
      create(:mitmachbox_phase, projekt: projekt_phase.projekt)

      expect(tab).to have_text(t_tafel("shared_hint"))
      expect(t_tafel("shared_hint")).to eq "Gilt für alle Mitmachbox-Phasen dieses Projekts."
    end

    it "stays away with one Mitmachbox phase" do
      create(:projekt_phase, projekt: projekt_phase.projekt)

      expect(tab).not_to have_text(t_tafel("shared_hint"))
    end
  end

  describe "preconditions" do
    it "is not available to a projekt manager who may not edit the phase" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :moderate, projekt: projekt_phase.projekt, projekt_manager: manager)
      login_as(manager.user)

      get tab_path
      get mitmachbox_tafel_preview_adm_projekts_phase_path(projekt_phase)
      patch mitmachbox_tafel_design_adm_projekts_phase_path(projekt_phase), params: { style_direction: "klar" }
      patch mitmachbox_tafel_source_adm_projekts_phase_path(projekt_phase), params: { tafel_source: "upload" }
      get mitmachbox_tafel_pdf_adm_projekts_phase_path(projekt_phase, kind: "foil")
      delete mitmachbox_tafel_asset_adm_projekts_phase_path(projekt_phase), params: { asset_id: "11" }
      post mitmachbox_tafel_upload_adm_projekts_phase_path(projekt_phase)
      delete mitmachbox_tafel_upload_adm_projekts_phase_path(projekt_phase), params: { kind: "foil" }

      expect(response).to have_http_status(:redirect)
      expect(Mitmachbox::Client).not_to have_received(:new)
    end

    context "when the integration is not configured" do
      let(:configured) { false }

      it "shows the setup text and calls nothing" do
        page = tab

        expect(page).to have_text(I18n.t("adm.projekts.phases.mitmachbox_overview.setup_first", locale: :de))
        expect(Mitmachbox::Client).not_to have_received(:new)
      end
    end

    context "when the phase has no survey yet" do
      it "shows the setup text and calls nothing" do
        projekt_phase.update_columns(mitmachbox_survey_id: nil)

        page = tab

        expect(page).to have_text(I18n.t("adm.projekts.phases.mitmachbox_overview.setup_first", locale: :de))
        expect(Mitmachbox::Client).not_to have_received(:new)
      end
    end

    it "redirects an action without a survey to the overview" do
      projekt_phase.update_columns(mitmachbox_survey_id: nil)

      patch mitmachbox_tafel_design_adm_projekts_phase_path(projekt_phase), params: { style_direction: "klar" }

      expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
    end

    it "shows an inline error when the platform fails" do
      allow(surveys).to receive(:find).and_raise(Mitmachbox::ConnectionError, "down")

      page = tab

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_err("connection"))
    end

    it "shows the board-specific text inline for a board of another project" do
      allow(projects).to receive(:find).and_raise(Mitmachbox::ForbiddenError.new(api_code: "foreign_project", http_status: 403))

      expect(tab).to have_text(t_err("tafel_foreign_project"))
    end
  end
end

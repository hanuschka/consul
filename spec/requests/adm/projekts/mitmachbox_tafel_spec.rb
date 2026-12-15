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
                    tafel_png: "PNGBYTES", foil_png: "FOILPNG", style_png: "STYLEPNG",
                    tafel_pdf: "%PDF tafel", foil_pdf: "%PDF folie",
                    tafel_template_pdf: "%PDF vorlage", foil_template_pdf: "%PDF folienvorlage")
  end
  let(:print_orders) do
    instance_double(Mitmachbox::Resources::PrintOrders,
                    list: { "data" => [], "options" => { "enabled" => false } }, create: {})
  end
  let(:project_results) do
    instance_double(Mitmachbox::Resources::ProjectResults, result_tafel: { "available" => false },
                                                           find: { "sources" => [] })
  end
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys, projects: projects, print_orders: print_orders, project_results: project_results) }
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

  # The project and the German date, as in every download name.
  def file_stem
    "#{projekt_phase.projekt.title.parameterize}-#{Mitmachbox.time_zone.today.iso8601}"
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

    it "explains the tab in a hint" do
      expect(tab).to have_css(".adm-hint__text", text: t_tafel("hint_text"))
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

    { "X-Sec-Purpose" => "prefetch", "Sec-Purpose" => "prefetch;prerender" }.each do |header, value|
      it "does not apply the defaults for a prefetch (#{header}: #{value})" do
        allow(Mitmachbox::TafelDefaults).to receive(:call).and_return(:applied)

        get tab_path, headers: { header => value }

        expect(response).to have_http_status(:ok)
        expect(Mitmachbox::TafelDefaults).not_to have_received(:call)
        expect(response.body).not_to include(t_tafel("defaults_applied"))
      end
    end

    it "keeps Turbo from prefetching the tab" do
      page = tab

      expect(page.find("a.adm-tab", text: "Tafel")["data-turbo-prefetch"]).to eq "false"
      expect(page.all("a.adm-tab[data-turbo-prefetch='false']").size).to eq 1
    end

    it "still shows the tab when the platform refuses the defaults" do
      allow(Mitmachbox::TafelDefaults).to receive(:call).and_raise(platform_error("invalid_design"))

      page = tab

      expect(response).to have_http_status(:ok)
      expect(page).to have_field("content[headline]", with: "Neuer Marktplatz")
      expect(page).not_to have_text(t_tafel("defaults_applied"))
    end
  end

  describe "layout" do
    def titles(page)
      page.all("h2, legend.kern-title").map(&:text).grep(/\A[0-9]+\. /)
    end

    it "numbers the sections of a designed board like the platform" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(false)

      expect(titles(tab)).to eq ["1. Tafel", "2. Farben", "3. Stil", "4. Logo und Bild", "5. Texte", "6. Druck"]
    end

    it "puts the draft with the AI before the texts when the AI is available" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)

      expect(titles(tab)).to eq ["1. Tafel", "2. Farben", "3. Stil", "4. Logo und Bild", "5. Entwurf mit KI", "6. Texte", "7. Druck"]
    end

    it "collapses the style to the current one" do
      summary = tab.find("details.kern-accordion summary")

      expect(summary).to have_text "Stil elegant"
      expect(summary).to have_text t_tafel("style.change")
      expect(tab).to have_no_css("details.kern-accordion[open]")
    end

    it "opens the style while none is chosen" do
      allow(projects).to receive(:find).and_return(project.merge("style_direction" => nil, "design" => {}))

      expect(tab).to have_css("details.kern-accordion[open] summary", text: t_tafel("style.choose"))
    end

    it "saves colours, style, pictures and texts with one button, joined to the design form by its id" do
      page = tab
      form_id = "mitmachbox_tafel_design"

      expect(page).to have_css("button[type=submit][form='#{form_id}']", count: 1)
      %w[brand_colors[primary] style_direction design[logo_asset_id] content[headline] content[dauer_minuten]].each do |name|
        expect(page).to have_css("[name='#{name}'][form='#{form_id}']", visible: :all)
      end
    end

    it "keeps the downloads in the section Druck and the preview on its own" do
      page = tab
      print = page.find("section[aria-labelledby='tafel-section-print']")

      expect(print).to have_css("a", text: t_tafel("download.pdf"))
      expect(print).to have_css("a", text: t_tafel("download.template"))
      expect(page.find("section[aria-labelledby='tafel-preview-title']")).to have_no_css("a", text: t_tafel("download.pdf"))
    end

    it "numbers the upload as the second section for a finished board" do
      allow(projects).to receive(:find).and_return(project.merge("tafel_source" => "upload"))

      expect(titles(tab)).to eq ["1. Tafel", "2. #{t_tafel("source.upload")}", "3. Druck"]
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

      %w[platform_header headline thema online_hinweis printed_url dauer_minuten].each do |key|
        expect(page).to have_text(t_tafel("fields.#{key}"))
      end
      expect(page).to have_css("legend", exact_text: "Leitfragen (höchstens 2)")
    end

    it "offers two leitfragen fields, filled from the board" do
      page = tab

      expect(page).to have_field("content[leitfragen][]", with: "Was fehlt Ihnen?")
      expect(page).to have_css("input[name='content[leitfragen][]']", count: 2)
    end

    it "offers the twelve styles as cards, the current one checked" do
      page = tab

      expect(page).to have_css("input[name='style_direction']", count: 12, visible: :all)
      expect(page).to have_checked_field("Stil elegant", visible: :all)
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
                                                           with_options: ["logo.png", "kopfbild.jpg", "Kein Logo"])
      expect(page).to have_select("design[image_asset_id]", selected: "kopfbild.jpg",
                                                            with_options: ["Kein Bild"])
      expect(I18n.t("adm.projekts.phases.mitmachbox_tafel.assets.no_logo", locale: :en)).to eq "No logo"
      expect(page).to have_field("file", type: "file", visible: :all)
      expect(page).to have_css("button", text: t_tafel("assets.upload"))
      expect(page).to have_css("button", text: t_tafel("assets.remove"), count: 2)
    end

    it "names the styles without a picture slot" do
      page = tab

      expect(page).to have_text(t_tafel("assets.no_image_slot"))
      %w[elegant amtlich foto freundlich verspielt hintergrundbild].each do |key|
        expect(page).to have_css("input[name='style_direction'][value='#{key}'][data-picture='true']", visible: :all)
      end
      expect(page).to have_css("input[name='style_direction'][value='klar'][data-picture='false']", visible: :all)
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

    it "keeps the typed texts and asks for a style when none is chosen" do
      patch path, params: params.except(:style_direction)
                                .deep_merge(content: { headline: "Getippte Überschrift" })

      page = Capybara.string(response.body)
      expect(projects).not_to have_received(:update)
      expect(response).to have_http_status(:ok)
      expect(page).to have_text("Bitte einen Stil wählen.")
      expect(page).to have_field("content[headline]", with: "Getippte Überschrift")
      expect(page).to have_field("content[leitfragen][]", with: "Zwei?")
      expect(page).to have_field("brand_colors[primary]", with: "#112233")
      expect(page).not_to have_checked_field("Stil elegant", visible: :all)
      expect(I18n.t("adm.projekts.phases.mitmachbox_tafel.style.missing", locale: :en)).to eq "Please choose a style."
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
      expect(page).to have_checked_field("Stil klar", visible: :all)
      expect(page).to have_text("„Überschrift“ darf höchstens 45 Zeichen lang sein.")
      expect(page).to have_css("form[data-turbo='false']")
    end

    it "explains an unknown platform refusal without leaking the code" do
      allow(projects).to receive(:update).and_raise(platform_error("unknown_platform_code", "Hauptfarbe fehlt"))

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
      allow(projects).to receive(:find).and_return(project.merge("tafel_upload" => { "filename" => "agentur.pdf" }))

      patch path, params: { tafel_source: "upload" }

      expect(projects).to have_received(:update).with(3, tafel_source: "upload")
      expect(response).to redirect_to(tab_path)
      expect(flash[:notice]).to eq "Gespeichert."
    end

    it "shows the upload without a request while no PDF is stored, which the platform would refuse" do
      patch path, params: { tafel_source: "upload" }

      expect(projects).not_to have_received(:update)
      expect(response).to redirect_to(mitmachbox_tafel_adm_projekts_phase_path(projekt_phase,
                                                                               choose: "upload"))
    end

    it "saves a choice as soon as it is made, without a button" do
      form = tab.find("form[action='#{path}']")

      expect(form["data-controller"]).to eq "shared--auto-submit-form"
      expect(form).not_to have_button(t_tafel("save"))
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
        expect(response.headers["Content-Disposition"]).to include("folie-#{file_stem}.pdf")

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
      expect(projects).not_to have_received(:style_png)
    end
  end

  describe "style cards" do
    let(:style_path) { mitmachbox_tafel_style_preview_adm_projekts_phase_path(projekt_phase, style: "klar") }

    it "shows every style with its card, loaded one after another by the controller" do
      page = tab

      images = page.all("details.kern-accordion img[data-src*='mitmachbox_tafel_style_preview']", visible: :all)
      expect(images.size).to eq project["style_directions"].size
      expect(images.map { |image| image[:src] }.compact).to be_empty
      expect(images.first["data-src"]).to include("style=#{project["style_directions"].first["key"]}")
      expect(images.first["data-adm--mitmachbox-tafel-target"]).to eq "card"
      expect(page).to have_css(".kern-row[data-controller~='adm--mitmachbox-tafel'] " \
                               "img[data-adm--mitmachbox-tafel-target='preview']")
      expect(page).to have_css("[data-adm--mitmachbox-tafel-target='previewNote'][hidden]", text: t_tafel("preview.unsaved_style"), visible: :all)
    end

    it "proxies the card of the style inline and lets the browser keep it" do
      get style_path

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "image/png"
      expect(response.body).to eq "STYLEPNG"
      expect(response.headers["Cache-Control"]).to include("max-age=3600")
      expect(projects).to have_received(:style_png).with(3, "klar")
    end

    it "answers 404 for a style key it cannot pass on" do
      get mitmachbox_tafel_style_preview_adm_projekts_phase_path(projekt_phase, style: "../tafel")

      expect(response).to have_http_status(:not_found)
      expect(projects).not_to have_received(:style_png)
    end

    it "answers 503 without a body when the platform cannot draw it" do
      allow(projects).to receive(:style_png).and_raise(Mitmachbox::ApiError.new(api_code: "image_unavailable", http_status: 503))

      get style_path

      expect(response).to have_http_status(:service_unavailable)
      expect(response.body).to be_empty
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
      expect(page).to have_css("li", text: "„Überschrift“ fehlt. Ohne diesen Text lässt sich " \
                                           "die Tafel nicht drucken.")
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

    it "keeps the download links out of Turbo, which would prefetch and fetch twice" do
      page = tab

      expect(page).to have_css("a[href='#{pdf_path}'][data-turbo='false']")
      expect(page).to have_css("a[href='#{template_path}'][data-turbo='false']")
    end

    it "proxies the board PDF as an attachment" do
      get pdf_path

      expect(response.body).to eq "%PDF tafel"
      expect(response.media_type).to eq "application/pdf"
      expect(response.headers["Content-Disposition"])
        .to include("attachment").and include("tafel-#{file_stem}.pdf")
      expect(projects).to have_received(:tafel_pdf).with(3)
    end

    it "proxies the agency template as an attachment" do
      get template_path

      expect(response.body).to eq "%PDF vorlage"
      expect(response.headers["Content-Disposition"])
        .to include("attachment").and include("vorlage-#{file_stem}.pdf")
    end

    it "redirects with the platform's reasons for a board that cannot be printed (tafel_invalid)" do
      allow(projects).to receive(:tafel_pdf).and_raise(
        platform_error("tafel_invalid", "Die Tafel kann so nicht gedruckt werden.",
                       details: { "errors" => ["Überschrift fehlt: ohne sie lässt sich die Tafel nicht drucken."] })
      )

      get pdf_path

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq ["Die Tafel kann so nicht gedruckt werden.",
                                   "„Überschrift“ fehlt. Ohne diesen Text lässt sich " \
                                   "die Tafel nicht drucken."]
    end

    it "redirects with the platform's message for text that does not fit (tafel_text_overflow)" do
      allow(projects).to receive(:tafel_pdf).and_raise(
        platform_error("tafel_text_overflow", "Der Text passt nicht in seinen Block.", details: { "kinds" => ["thema"] })
      )

      get pdf_path

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq "Der Text passt nicht in seinen Block."
    end

    it "keeps the platform's message for not_a_foil_project, which also names the project's own foil" do
      allow(projects).to receive(:tafel_pdf).and_raise(
        platform_error("not_a_foil_project", "Dieses Projekt druckt keine Folie.")
      )

      get pdf_path

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq "Dieses Projekt druckt keine Folie."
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
      allow(projects).to receive(:upload_asset) do |id, io:, filename:, content_type:, width: nil, height: nil|
        sent = { id: id, bytes: io.read, filename: filename, content_type: content_type, width: width, height: height }
        project
      end

      post upload_path, params: { file: upload("PNGDATA", name: "neu.png", type: "image/png") }

      expect(sent).to eq(id: 3, bytes: "PNGDATA", filename: "neu.png", content_type: "image/png", width: nil, height: nil)
      expect(response).to redirect_to(tab_path)
      expect(flash[:notice]).to eq t_tafel("assets.uploaded")
    end

    it "sends the pixel size of a PNG or JPEG with the upload" do
      post upload_path, params: { file: upload(file_fixture("logo_header.png").binread, name: "logo.png", type: "image/png") }
      post upload_path, params: { file: upload(file_fixture("clippy.jpg").binread, name: "bild.jpg", type: "image/jpeg") }

      expect(projects).to have_received(:upload_asset)
        .with(3, hash_including(filename: "logo.png", width: 223, height: 80))
      expect(projects).to have_received(:upload_asset)
        .with(3, hash_including(filename: "bild.jpg", width: 475, height: 475))
    end

    it "sends no pixel size for an SVG" do
      post upload_path, params: { file: upload("<svg width='10' height='10'/>", name: "logo.svg", type: "image/svg+xml") }

      expect(projects).to have_received(:upload_asset)
        .with(3, hash_including(filename: "logo.svg", width: nil, height: nil))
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

        expect(page).to have_field(t_tafel("upload.file"), type: "file", visible: :all)
        expect(page).to have_css("input[type=file][accept*='pdf']", visible: :all)
        expect(page).to have_css("form[action='#{upload_path}'] button", text: t_tafel("upload.submit"))
        expect(page).to have_css("form[action='#{upload_path}'] button", text: t_tafel("upload.remove"))
        expect(page).to have_css("a", text: t_tafel("download.template"))
        expect(page).to have_css("img[src*='mitmachbox_tafel_preview']")
      end

      context "with a result without bleed, CMYK conversion, QR code and warnings" do
        let(:tafel_upload) do
          report.merge("bleed" => false, "converted" => false, "qr_targets" => [], "warnings" => [])
        end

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
          expect(page).to have_field(t_tafel("upload.file"), type: "file", visible: :all)
        end
      end
    end

    context "when the board is designed" do
      let(:tafel_upload) { nil }

      it "shows the design and no upload" do
        page = tab

        expect(page).not_to have_field(t_tafel("upload.file"), type: "file", visible: :all)
        expect(page).to have_field("content[headline]")
      end

      it "shows only the upload once it is chosen, since the platform switches to it only with a file" do
        get tab_path, params: { choose: "upload" }
        page = Capybara.string(response.body)

        expect(page).to have_field(t_tafel("upload.file"), type: "file", visible: :all)
        expect(page).to have_checked_field(t_tafel("source.upload"))
        expect(page).to have_text(t_tafel("upload.pending"))
        expect(page).not_to have_field("content[headline]")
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

        expect(response).to redirect_to(
          mitmachbox_tafel_adm_projekts_phase_path(projekt_phase, choose: "upload")
        )
        expect(flash[:alert]).to eq "Plattform-Text"

        follow_redirect!
        page = Capybara.string(response.body)
        expect(page).to have_text("Plattform-Text")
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

      expect(response).to redirect_to(mitmachbox_tafel_adm_projekts_phase_path(projekt_phase,
                                                                               choose: "upload"))
      expect(flash[:alert]).to eq t_err("upload_busy")
    end

    it "refuses a file over 50 MB without a request" do
      allow(projects).to receive(:upload_tafel)

      post upload_path, params: { file: pdf_upload("x" * (50.megabytes + 1)) }

      expect(projects).not_to have_received(:upload_tafel)
      expect(response).to redirect_to(mitmachbox_tafel_adm_projekts_phase_path(projekt_phase,
                                                                               choose: "upload"))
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
      expect(flash[:notice]).to eq t_tafel("upload.removed")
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

    describe "check report rows" do
      let(:tafel_source) { "upload" }

      it "marks each row as fine or as a warning" do
        page = tab

        expect(page).to have_css("li[data-status=ok]", text: t_tafel("upload.bleed_yes"))
        expect(page).to have_css("li[data-status=ok]", text: t_tafel("upload.converted"))
        expect(page).to have_css("li[data-status=ok]", text: "https://mmb.example/abc")
        expect(page).to have_css("li[data-status=warning]", text: "Keine Schnittmarken gefunden.")
        expect(page).to have_css("li[data-status] .kern-icon--check", count: 3)
        expect(page).to have_css("li[data-status] .kern-icon--warning", count: 1)
      end

      context "without bleed and QR code" do
        let(:tafel_upload) do
          report.merge("bleed" => false, "converted" => false, "qr_targets" => [], "warnings" => [])
        end

        it "shows both as warnings" do
          page = tab

          expect(page).to have_css("li[data-status=warning]", text: t_tafel("upload.bleed_no"))
          expect(page).to have_css("li[data-status=warning]", text: t_tafel("upload.no_qr"))
        end
      end

      context "with a QR code that could not be checked, reported twice" do
        let(:tafel_upload) do
          report.merge("qr_targets" => [], "warnings" => ["Der QR-Code konnte nicht geprüft werden.",
                                                          "Der QR-Code konnte nicht geprüft werden."])
        end

        it "says it once and not also that none was found" do
          page = tab

          expect(page).to have_css("li[data-status=warning]",
                                   text: "Der QR-Code konnte nicht geprüft werden.", count: 1)
          expect(page).not_to have_text(t_tafel("upload.no_qr"))
        end
      end
    end

    describe "a refused file" do
      let(:upload_tab_path) { mitmachbox_tafel_adm_projekts_phase_path(projekt_phase, choose: "upload") }

      it "passes the platform's measurement through" do
        message = "Die Tafel muss 420 × 594 mm groß sein (mit Beschnitt 426 × 600 mm), " \
                  "die hochgeladene Seite misst 209,9 × 297 mm."
        allow(projects).to receive(:upload_tafel).and_raise(platform_error("tafel_format", message))

        post upload_path, params: { file: pdf_upload }

        expect(flash[:alert]).to eq message
      end

      it "stays in the upload area for the next try" do
        allow(projects).to receive(:upload_tafel).and_raise(platform_error("tafel_format"))

        post upload_path, params: { file: pdf_upload }

        expect(response).to redirect_to(upload_tab_path)
      end

      it "stays in the upload area for a file of another type" do
        post upload_path, params: { file: pdf_upload("PNG", name: "tafel.png", type: "image/png") }

        expect(response).to redirect_to(upload_tab_path)
      end
    end

    describe "removing an upload" do
      let(:tafel_source) { "upload" }

      it "asks first and names what prints afterwards" do
        form = tab.find("form[action='#{upload_path}'][data-turbo-confirm]")

        expect(form["data-turbo-confirm"]).to eq t_tafel("upload.remove_confirm")
        expect(t_tafel("upload.remove_confirm"))
          .to eq "Hochgeladene Tafel entfernen? Danach gilt wieder die gestaltete Tafel."
      end

      it "says that the designed board prints again" do
        allow(projects).to receive(:delete_tafel_upload).and_return(project)

        delete upload_path

        expect(flash[:notice]).to eq "Entfernt, es gilt wieder die gestaltete Tafel."
      end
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

      it "offers the foil upload with a kind marker once an own foil is chosen" do
        get tab_path, params: { choose: "upload" }
        page = Capybara.string(response.body)

        expect(page).to have_css("form[action='#{upload_path}'] input[name=kind][value=foil]", visible: :all)
        expect(page).to have_field(t_tafel("upload.file"), type: "file", visible: :all)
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
        expect(flash[:notice]).to eq "Entfernt, es gilt wieder die erzeugte Folie."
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
    let(:client) { instance_double(Mitmachbox::Client, surveys: surveys, projects: projects, versions: versions, print_orders: print_orders, project_results: project_results) }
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
      expect(page).to have_checked_field("Stil klar", visible: :all)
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
      expect(page).to have_checked_field("Stil freundlich", visible: :all)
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

      expect(Capybara.string(response.body)).to have_checked_field("Stil elegant", visible: :all)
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

  describe "print order" do
    let(:order_options) do
      { "enabled" => true, "delivery_days" => "5 bis 8 Werktage",
        "kinds" => { "tafel" => { "label" => "Projekttafel A2", "unit_price_cents" => 14_900 } },
        "defaults" => { "delivery_address" => "Rathaus\nMarkt 1\n12345 Beispiel", "contact_name" => "Anna Beispiel",
                        "contact_phone" => "0123 456", "billing_address" => nil } }
    end
    let(:previous_orders) do
      [{ "id" => 5, "number" => "MB-2026-0005", "kind" => "tafel", "kind_label" => "Projekttafel A2", "quantity" => 2,
         "unit_price_cents" => 14_900, "total_cents" => 29_800, "status" => "versendet",
         "ordered_by" => "Anna Beispiel", "created_at" => "2026-11-03T10:15:00Z" },
       { "id" => 6, "number" => "MB-2026-0006", "kind" => "tafel", "kind_label" => "Projekttafel A2", "quantity" => 1,
         "unit_price_cents" => 14_900, "total_cents" => 14_900, "status" => "bestellt",
         "ordered_by" => "Ben Muster", "created_at" => "2026-11-08T08:00:00Z" }]
    end
    let(:created_order) { { "id" => 9, "number" => "MB-2026-0009", "status" => "bestellt" } }
    let(:order_path) { mitmachbox_tafel_order_adm_projekts_phase_path(projekt_phase) }
    let(:order_params) do
      { quantity: "2", delivery_address: " Rathaus\nMarkt 1 ", contact_name: "Anna Beispiel", contact_phone: "0123 456",
        billing_address: "Buchhaltung\nPostfach 2", order_reference: "AZ 77", message: "Bitte vor dem 20. liefern" }
    end

    before do
      allow(print_orders).to receive(:list).and_return("data" => previous_orders, "options" => order_options)
      allow(print_orders).to receive(:create).and_return(created_order)
    end

    # German, with the euro sign behind: "298,00 €", never "$298.00".
    def money(cents)
      euros, rest = format("%.2f", cents / 100.0).split(".")
      "#{euros.reverse.scan(/\d{1,3}/).join(".").reverse},#{rest} €"
    end

    def order_dialog(page)
      page.find("dialog#mitmachbox-tafel-order-dialog", visible: :all)
    end

    it "labels the copy as the plan says" do
      expect(t_tafel("orders.title")).to eq "Druck bestellen"
      expect(t_tafel("orders.button_tafel")).to eq "Tafel bestellen"
      expect(t_tafel("orders.button_foil")).to eq "Folie bestellen"
      expect(t_tafel("orders.submit")).to eq "Verbindlich bestellen"
      expect(t_tafel("orders.invoice")).to eq "Die Rechnung kommt von demokratie.today."
      expect(t_tafel("orders.created", number: "N1", email: "a@b.de"))
        .to eq "Die Bestellung N1 ist eingegangen. Die Bestätigung geht an a@b.de."
    end

    describe "the list of previous orders" do
      it "shows number, kind, quantity, total with euro formatting, status, orderer and date" do
        page = tab

        expect(page).to have_text(t_tafel("orders.title"))
        %w[number kind quantity total status ordered_by date].each do |column|
          expect(page).to have_css("th", text: t_tafel("orders.columns.#{column}"))
        end
        row = page.find("tr", text: "MB-2026-0005")
        expect(row).to have_text("Projekttafel A2")
        expect(row).to have_text("2")
        expect(row).to have_text(money(29_800))
        expect(row).to have_text("versendet")
        expect(row).to have_text("Anna Beispiel")
        expect(row).to have_text("03.11.2026")
        expect(page.find("tr", text: "MB-2026-0006")).to have_text(money(14_900))
      end

      it "loads the list once per page view" do
        tab

        expect(print_orders).to have_received(:list).with(3).once
      end

      it "shows no table without orders but keeps the button" do
        allow(print_orders).to receive(:list).and_return("data" => [], "options" => order_options)

        page = tab

        expect(page).not_to have_css("th", text: t_tafel("orders.columns.number"))
        expect(page).to have_css("button", text: t_tafel("orders.button_tafel"))
      end

      it "keeps the tab working and shows the platform's message when the list fails" do
        allow(print_orders).to receive(:list).and_raise(platform_error("print_orders_disabled", "Aus"))

        page = tab

        expect(response).to have_http_status(:ok)
        expect(page).to have_text(t_err("print_orders_disabled"))
        expect(page).to have_field("content[headline]", with: "Neuer Marktplatz")
        expect(page).not_to have_css("button", text: t_tafel("orders.button_tafel"))
      end

      it "shows the connection text when the platform is down" do
        allow(print_orders).to receive(:list).and_raise(Mitmachbox::ConnectionError, "down")

        page = tab

        expect(response).to have_http_status(:ok)
        expect(page).to have_text(t_err("connection"))
      end
    end

    describe "the order dialog" do
      it "shows kind, unit price, quantity with total, fields, delivery time, invoice line and submit" do
        dialog = order_dialog(tab)

        expect(dialog.text(:all)).to include("Projekttafel A2")
        expect(dialog.text(:all)).to include(money(14_900))
        expect(dialog).to have_field("quantity", with: "1", type: "number", visible: :all)
        expect(dialog.find_field("quantity", visible: :all)[:min]).to eq "1"
        expect(dialog.find_field("quantity", visible: :all)[:max]).to eq "10"
        expect(dialog.text(:all)).to include(t_tafel("orders.total", amount: money(14_900)))
        expect(dialog.text(:all)).to include(t_tafel("orders.delivery_time", days: "5 bis 8 Werktage"))
        expect(dialog.text(:all)).to include(t_tafel("orders.invoice"))
        expect(dialog).to have_css("button[type=submit]", text: t_tafel("orders.submit"), visible: :all)
        %w[delivery_address contact_name contact_phone billing_address order_reference message].each do |field|
          expect(dialog).to have_field(field, visible: :all)
          expect(dialog.text(:all)).to include(t_tafel("orders.#{field}"))
        end
        expect(dialog.find_field("delivery_address", visible: :all)[:required]).to be_present
        expect(dialog.find_field("contact_name", visible: :all)[:required]).to be_present
      end

      it "limits the fields to the platform's lengths" do
        dialog = order_dialog(tab)

        { "delivery_address" => "500", "contact_name" => "200", "contact_phone" => "50", "billing_address" => "500",
          "order_reference" => "100", "message" => "2000" }.each do |field, maxlength|
          expect(dialog.find_field(field, visible: :all)[:maxlength]).to eq maxlength
        end
      end

      it "disables the submit button once the order is sent" do
        form = order_dialog(tab).find("form", visible: :all)

        expect(form["data-action"]).to include("submit->adm--mitmachbox-order#disable")
        expect(form).to have_css("button[type=submit][data-adm--mitmachbox-order-target='submit']:not([disabled])",
                                 visible: :all)
      end

      it "is closed, prefilled from the platform's defaults and sent without Turbo" do
        dialog = order_dialog(tab)

        expect(dialog["data-mitmachbox-dialog-auto-open-value"]).to eq "false"
        expect(dialog.find_field("contact_name", visible: :all).value).to eq "Anna Beispiel"
        expect(dialog.find_field("delivery_address", visible: :all).value.to_s).to include("Markt 1")
        expect(dialog.find("form", visible: :all)["data-turbo"]).to eq "false"
        expect(dialog.find("form", visible: :all)["action"]).to eq order_path
      end

      it "is opened by the button" do
        page = tab
        button = page.find("button", text: t_tafel("orders.button_tafel"))

        expect(button["aria-controls"]).to eq "mitmachbox-tafel-order-dialog"
        expect(order_dialog(page)["data-controller"]).to include("mitmachbox-dialog")
      end

      it "is not offered when the platform has no price for the kind" do
        allow(print_orders).to receive(:list).and_return("data" => [], "options" => order_options.merge("kinds" => {}))

        expect(tab).not_to have_css("button", text: t_tafel("orders.button_tafel"))
      end
    end

    describe "disabled orders" do
      it "shows the text and neither button nor dialog" do
        allow(print_orders).to receive(:list)
          .and_return("data" => previous_orders, "options" => order_options.merge("enabled" => false))

        page = tab

        expect(page).to have_text(t_tafel("orders.disabled_hint"))
        expect(t_tafel("orders.disabled_hint")).to eq "Die Bestellung über die Plattform ist für " \
                                                      "dieses Projekt nicht freigeschaltet. " \
                                                      "Die Druckdatei oben geht an jede Druckerei."
        expect(page).not_to have_text(t_tafel("orders.hint"))
        expect(page).not_to have_css("button", text: t_tafel("orders.button_tafel"))
        expect(page).not_to have_css("dialog#mitmachbox-tafel-order-dialog", visible: :all)
        expect(page).to have_text("MB-2026-0005")
      end
    end

    context "when the project prints the foil" do
      let(:tafel_source) { "foil" }

      before do
        foil_kinds = { "foil" => { "label" => "Folie 380 x 280", "unit_price_cents" => 3900 } }
        allow(print_orders).to receive(:list)
          .and_return("data" => [], "options" => order_options.merge("kinds" => foil_kinds))
      end

      it "offers the foil and orders the foil kind" do
        page = tab

        expect(page).to have_css("button", text: t_tafel("orders.button_foil"))
        expect(page).not_to have_css("button", text: t_tafel("orders.button_tafel"))
        expect(order_dialog(page).text(:all)).to include("Folie 380 x 280")

        post order_path, params: order_params

        expect(print_orders).to have_received(:create).with(3, hash_including(kind: "foil"))
      end
    end

    describe "ordering" do
      it "sends exactly the dialog fields plus the board's kind" do
        post order_path, params: order_params

        expect(print_orders).to have_received(:create).with(
          3,
          { kind: "tafel", quantity: 2, delivery_address: "Rathaus\nMarkt 1", contact_name: "Anna Beispiel",
            contact_phone: "0123 456", billing_address: "Buchhaltung\nPostfach 2", order_reference: "AZ 77",
            message: "Bitte vor dem 20. liefern" }
        )
      end

      it "leaves out optional fields that stay empty" do
        post order_path, params: { quantity: "1", delivery_address: "Rathaus", contact_name: "Anna",
                                   contact_phone: " ", billing_address: "", order_reference: "", message: "" }

        expect(print_orders).to have_received(:create).with(
          3, { kind: "tafel", quantity: 1, delivery_address: "Rathaus", contact_name: "Anna" }
        )
      end

      it "does not take the kind from the request" do
        post order_path, params: order_params.merge(kind: "result_tafel")

        expect(print_orders).to have_received(:create).with(3, hash_including(kind: "tafel"))
      end

      it "redirects with the order number and the current user's email" do
        post order_path, params: order_params

        expect(response).to redirect_to(tab_path)
        expect(flash[:notice]).to eq t_tafel("orders.created", number: "MB-2026-0009", email: admin.email)
      end

      it "takes the order an existing double click returns as success" do
        allow(print_orders).to receive(:create).and_return(created_order.merge("number" => "MB-2026-0005"))

        post order_path, params: order_params

        expect(flash[:notice]).to include("MB-2026-0005")
      end

      {
        "no answer in time (connection error)" => -> { Mitmachbox::ConnectionError.new("Net::ReadTimeout") },
        "a gateway timeout" => -> { Mitmachbox::ApiError.new(http_status: 504) },
        "a bad gateway" => -> { Mitmachbox::ApiError.new(http_status: 502) }
      }.each do |label, build|
        it "says the order may have been placed and sends the admin to the list for #{label}" do
          allow(print_orders).to receive(:create).and_raise(build.call)

          post order_path, params: order_params

          expect(response).to redirect_to(tab_path)
          expect(flash[:alert]).to eq "Die Bestellung wurde möglicherweise angelegt. " \
                                      "Bitte prüfen Sie die Liste, bevor Sie erneut bestellen."
        end
      end

      it "has the English text for an order that may have been placed" do
        expect(I18n.t("adm.projekts.phases.mitmachbox_tafel.orders.maybe_created", locale: :en))
          .to eq "The order may have been placed. Please check the list before ordering again."
      end

      it "goes back to the tab with a flash when the platform fails otherwise" do
        allow(print_orders).to receive(:create).and_raise(Mitmachbox::ApiError.new(http_status: 500))

        post order_path, params: order_params

        expect(response).to redirect_to(tab_path)
        expect(flash[:alert]).not_to include("möglicherweise")
      end

      it "says the platform is unreachable when it fails before the order is sent" do
        allow(projects).to receive(:find).and_raise(Mitmachbox::ConnectionError, "down")

        post order_path, params: order_params

        expect(print_orders).not_to have_received(:create)
        expect(response).to redirect_to(tab_path)
        expect(flash[:alert]).to eq t_err("connection")
      end

      it "goes back to the tab with a flash for a project of another integration" do
        allow(projects).to receive(:find).and_raise(Mitmachbox::ForbiddenError.new(api_code: "foreign_project", http_status: 403))

        post order_path, params: order_params

        expect(print_orders).not_to have_received(:create)
        expect(response).to redirect_to(tab_path)
      end
    end

    describe "missing or wrong input" do
      it "refuses without delivery address and contact person, keeps the values and calls nothing" do
        post order_path, params: order_params.merge(delivery_address: "  ", contact_name: "")
        page = Capybara.string(response.body)

        expect(response).to have_http_status(:ok)
        expect(print_orders).not_to have_received(:create)
        dialog = order_dialog(page)
        expect(dialog["data-mitmachbox-dialog-auto-open-value"]).to eq "true"
        expect(dialog.text(:all)).to include(t_tafel("orders.errors.required"))
        expect(dialog.find_field("quantity", visible: :all).value).to eq "2"
        expect(dialog.find_field("order_reference", visible: :all).value).to eq "AZ 77"
        expect(dialog.find_field("message", visible: :all).value.to_s).to include("20. liefern")
      end

      it "refuses a quantity outside 1 to 10 without a request" do
        %w[0 11 abc].each do |quantity|
          post order_path, params: order_params.merge(quantity: quantity)

          expect(order_dialog(Capybara.string(response.body)).text(:all)).to include(t_tafel("orders.errors.quantity"))
        end
        expect(print_orders).not_to have_received(:create)
      end

      it "still renders the whole tab around the open dialog" do
        post order_path, params: order_params.merge(contact_name: "")
        page = Capybara.string(response.body)

        expect(page).to have_field("content[headline]", with: "Neuer Marktplatz")
        expect(page).to have_text("MB-2026-0005")
      end
    end

    describe "a platform refusal" do
      it "opens the dialog again with the values kept and the platform's reasons" do
        refusal = platform_error("tafel_invalid", "Die Tafel ist noch nicht druckbereit.",
                                 details: { "errors" => ["Überschrift fehlt"] })
        allow(print_orders).to receive(:create).and_raise(refusal)

        post order_path, params: order_params
        page = Capybara.string(response.body)

        expect(response).to have_http_status(:ok)
        dialog = order_dialog(page)
        expect(dialog["data-mitmachbox-dialog-auto-open-value"]).to eq "true"
        expect(dialog.text(:all)).to include("Die Tafel ist noch nicht druckbereit.")
        expect(dialog.text(:all)).to include("Überschrift fehlt")
        expect(dialog.find_field("quantity", visible: :all).value).to eq "2"
        expect(dialog.find_field("delivery_address", visible: :all).value.to_s).to include("Rathaus")
        expect(dialog.find_field("contact_name", visible: :all).value).to eq "Anna Beispiel"
        expect(dialog.find_field("billing_address", visible: :all).value.to_s).to include("Postfach 2")
        expect(flash[:notice]).to be_nil
      end

      it "shows the German text of a known code" do
        allow(print_orders).to receive(:create).and_raise(platform_error("email_required"))

        post order_path, params: order_params

        expect(order_dialog(Capybara.string(response.body)).text(:all)).to include(t_err("email_required"))
      end

      it "shows the platform's message for tafel_text_overflow" do
        allow(print_orders).to receive(:create)
          .and_raise(platform_error("tafel_text_overflow", "Der Text passt nicht auf die Tafel."))

        post order_path, params: order_params

        expect(order_dialog(Capybara.string(response.body)).text(:all)).to include("Der Text passt nicht auf die Tafel.")
      end

      it "loads the list once for the re-rendered tab" do
        allow(print_orders).to receive(:create).and_raise(platform_error("tafel_invalid"))

        post order_path, params: order_params

        expect(print_orders).to have_received(:list).once
      end
    end

    describe "the result board order" do
      let(:result_kinds) do
        { "tafel" => { "label" => "Projekttafel A2", "unit_price_cents" => 14_900 },
          "result_tafel" => { "label" => "Ergebnis-Tafel A2", "unit_price_cents" => 9_900 } }
      end
      let(:result_available) { true }
      let(:project_results) do
        instance_double(Mitmachbox::Resources::ProjectResults,
                        result_tafel: { "available" => result_available, "saved" => true, "content" => {},
                                        "figure_options" => [], "limits" => {} },
                        find: { "sources" => [] }, social_graphics: { "press" => [], "backdrops" => {} })
      end
      let(:result_dialog_id) { "mitmachbox-result-order-dialog" }

      before do
        allow(print_orders).to receive(:list).and_return("data" => [], "options" => order_options.merge("kinds" => result_kinds))
      end

      let(:section_path) { mitmachbox_result_tafel_section_adm_projekts_phase_path(projekt_phase) }
      let(:back_path) { press_adm_projekts_projekt_path(projekt_phase.projekt, anchor: "mitmachbox_result_tafel") }

      def result_dialog(page)
        page.find("dialog##{result_dialog_id}", visible: :all)
      end

      # The result board sits on the press page, loaded from its own section.
      def result_section
        get section_path
        Capybara.string(response.body)
      end

      def foil_project!
        allow(projects).to receive(:find).and_return(project.merge("tafel_source" => "foil"))
        allow(print_orders).to receive(:list).and_return(
          "data" => [], "options" => order_options.merge(
            "kinds" => { "foil" => { "label" => "Folie", "unit_price_cents" => 4_900 },
                         "result_foil" => { "label" => "Ergebnis-Folie", "unit_price_cents" => 3_900 } }
          )
        )
      end

      it "labels the buttons as the plan says" do
        expect(t_tafel("orders.button_result_tafel")).to eq "Ergebnis-Tafel drucken lassen"
        expect(t_tafel("orders.button_result_foil")).to eq "Ergebnis-Folie drucken lassen"
      end

      it "offers the result board with the delivered label and price in the result section" do
        page = result_section

        section = page.find("#mitmachbox-result-tafel")
        expect(section).to have_css("button[aria-controls='#{result_dialog_id}']", text: t_tafel("orders.button_result_tafel"))
        dialog = result_dialog(page)
        expect(dialog.text(:all)).to include("Ergebnis-Tafel A2", money(9_900))
        expect(dialog).to have_css("input[type=hidden][name=result][value='1']", visible: :all)
        expect(order_dialog(tab)).to have_no_css("input[name=result]", visible: :all)
      end

      it "leaves the result board out of the Tafel tab and points to the press page" do
        page = tab

        expect(page).to have_no_css("#mitmachbox-result-tafel")
        expect(page).to have_no_css("dialog##{result_dialog_id}", visible: :all)
        expect(page).to have_css("a[href='#{back_path}']", text: t_tafel("print.result_link"))
      end

      it "orders the result board with Turbo inside its frame, the board without" do
        expect(result_dialog(result_section).find("form", visible: :all)["data-turbo"]).to be_nil
        expect(order_dialog(tab).find("form", visible: :all)["data-turbo"]).to eq "false"
      end

      context "while the result board is unavailable" do
        let(:result_available) { false }

        it "offers no result order" do
          expect(result_section).to have_no_css("dialog##{result_dialog_id}", visible: :all)
        end

        it "still says why a refused result order failed, since no dialog can show it" do
          allow(print_orders).to receive(:create).and_raise(
            platform_error("insights_not_approved", "Keine Kernaussagen freigegeben.")
          )

          post order_path, params: order_params.merge(result: "1")

          expect(response).to redirect_to(back_path)
          expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.insights_not_approved", locale: :de)
        end

        it "joins several reasons with a space" do
          allow(print_orders).to receive(:create).and_raise(
            platform_error("result_tafel_incomplete", "x", details: { "errors" => ["Es fehlt: So geht es weiter"] })
          )

          post order_path, params: order_params.merge(result: "1")

          expect(response).to redirect_to(back_path)
          expect(flash[:alert]).to include("Es fehlt: So geht es weiter")
        end

        it "still renders a refused board order in its own dialog" do
          allow(print_orders).to receive(:create).and_raise(platform_error("tafel_invalid"))

          post order_path, params: order_params

          expect(response).to have_http_status(:ok)
          expect(order_dialog(Capybara.string(response.body))["data-mitmachbox-dialog-auto-open-value"]).to eq "true"
        end
      end

      it "offers the result foil on a Dauertafel" do
        foil_project!

        page = result_section

        expect(page.find("#mitmachbox-result-tafel")).to have_css("button", text: t_tafel("orders.button_result_foil"))
        expect(result_dialog(page).text(:all)).to include("Ergebnis-Folie", money(3_900))
      end

      it "orders the result board with result=1" do
        post order_path, params: order_params.merge(result: "1")

        expect(print_orders).to have_received(:create).with(3, hash_including(kind: "result_tafel", quantity: 2))
        expect(response).to redirect_to(back_path)
      end

      it "goes back into the frame after a result order from it" do
        post order_path, params: order_params.merge(result: "1"), headers: { "Turbo-Frame" => "mitmachbox_result_tafel" }

        expect(response).to redirect_to(section_path)
      end

      it "orders the result foil for a Dauertafel" do
        foil_project!

        post order_path, params: order_params.merge(result: "1")

        expect(print_orders).to have_received(:create).with(3, hash_including(kind: "result_foil"))
      end

      it "brings the German reason back in the result dialog, once, and leaves the board dialog closed" do
        allow(print_orders).to receive(:create).and_raise(
          platform_error("result_tafel_incomplete", "Die Ergebnis-Tafel kann so nicht gedruckt werden.",
                         details: { "errors" => ["Es fehlt: So geht es weiter"] })
        )

        post order_path, params: order_params.merge(result: "1"), headers: { "Turbo-Frame" => "mitmachbox_result_tafel" }
        page = Capybara.string(response.body)

        expect(response).to have_http_status(:unprocessable_entity)
        expect(page).to have_css("turbo-frame#mitmachbox_result_tafel")
        dialog = result_dialog(page)
        expect(dialog["data-mitmachbox-dialog-auto-open-value"]).to eq "true"
        expect(dialog.text(:all)).to include("Die Ergebnis-Tafel ist noch nicht vollständig: Es fehlt: So geht es weiter")
        expect(dialog.text(:all).scan("Es fehlt: So geht es weiter").size).to eq 1
        expect(dialog.find_field("contact_name", visible: :all).value).to eq "Anna Beispiel"
        expect(page).to have_no_css("dialog#mitmachbox-tafel-order-dialog", visible: :all)
      end
    end

    describe "preconditions" do
      it "is not available to a projekt manager who may not edit the phase" do
        manager = create(:projekt_manager)
        create(:projekt_manager_assignment, :moderate, projekt: projekt_phase.projekt, projekt_manager: manager)
        login_as(manager.user)

        post order_path, params: order_params

        expect(response).to have_http_status(:redirect)
        expect(Mitmachbox::Client).not_to have_received(:new)
      end

      it "redirects without a survey to the overview and orders nothing" do
        projekt_phase.update_columns(mitmachbox_survey_id: nil)

        post order_path, params: order_params

        expect(response).to redirect_to(mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
        expect(print_orders).not_to have_received(:create)
      end
    end
  end

  describe "texts of the design form" do
    def limits(leitfragen)
      { "platform_header" => 40, "headline" => 45, "leitfragen" => leitfragen, "leitfrage" => 90,
        "thema" => 320, "online_hinweis" => 180, "printed_url" => 60 }
    end

    it "names a single Leitfrage field in the singular" do
      allow(projects).to receive(:find).and_return(project.merge("content_limits" => limits(1)))

      page = tab

      expect(page).to have_css("legend", exact_text: "Leitfrage")
      expect(page).to have_css("input[aria-label='Leitfrage 1']")
      expect(page).not_to have_text("Leitfragen (höchstens")
    end

    it "names the number of Leitfragen the style allows" do
      allow(projects).to receive(:find).and_return(project.merge("content_limits" => limits(3)))

      page = tab

      expect(page).to have_css("legend", exact_text: "Leitfragen (höchstens 3)")
      expect(page).to have_css("input[aria-label='Leitfrage 3']")
    end
  end

  describe "style cards layout" do
    it "puts several small cards in a row" do
      page = tab

      expect(page).to have_css("[style*='minmax(9rem, 1fr)'] input[name=style_direction]",
                               count: 12, visible: :all)
    end
  end

  describe "colour fields" do
    def color_field(page, name)
      page.find("[data-controller=adm--mitmachbox-color]", text: t_tafel("colors.#{name}"))
    end

    it "shows an empty secondary colour as none, not as black" do
      allow(projects).to receive(:find)
        .and_return(project.merge("brand_colors" => { "primary" => "#005a9c" }))

      field = color_field(tab, "secondary")

      expect(field).to have_css("[data-adm--mitmachbox-color-target=empty]", text: t_tafel("colors.none"))
      expect(field).to have_css("input[type=color][hidden]", visible: :all)
    end

    it "shows a set colour in the picker" do
      field = color_field(tab, "primary")

      expect(field).to have_css("input[type=color][value='#005a9c']:not([hidden])")
      expect(field).to have_css("[data-adm--mitmachbox-color-target=empty][hidden]", visible: :all)
    end
  end

  describe "unsaved changes" do
    let(:path) { mitmachbox_tafel_design_adm_projekts_phase_path(projekt_phase) }

    def guard(page)
      page.find("[data-controller~='adm--unsaved-changes']")
    end

    it "watches the design form and asks before leaving it unsaved" do
      element = guard(tab)

      expect(element["data-adm--unsaved-changes-form-value"]).to eq "mitmachbox_tafel_design"
      expect(element["data-adm--unsaved-changes-dirty-value"]).to eq "false"
      expect(element["data-adm--unsaved-changes-message-value"]).to eq t_tafel("unsaved")
    end

    it "counts the typed values of a refused save as unsaved and puts the tab's address back" do
      patch path, params: { content: { headline: "Neu" }, style_direction: "" }
      page = Capybara.string(response.body)

      expect(guard(page)["data-adm--unsaved-changes-dirty-value"]).to eq "true"
      expect(page.find("[data-controller~='adm--mitmachbox-tafel']")["data-adm--mitmachbox-tafel-url-value"])
        .to eq tab_path
    end

    it "leaves the address alone on the tab itself" do
      element = tab.find("[data-controller~='adm--mitmachbox-tafel']")

      expect(element["data-adm--mitmachbox-tafel-url-value"]).to be_blank
    end
  end

  describe "problems in upload mode" do
    let(:tafel_source) { "upload" }
    let(:project_extras) do
      { "design_errors" => ["Thema fehlt: ohne sie lässt sich die Tafel nicht drucken."],
        "print_warnings" => ["Das Logo ist sehr klein."] }
    end

    it "lists nothing of the designed board, which does not print" do
      page = tab

      expect(page).not_to have_text(t_tafel("problems.title"))
      expect(page).not_to have_text("Thema fehlt")
    end
  end

  describe "problem texts" do
    let(:project_extras) do
      { "design_errors" => ["Thema fehlt: ohne sie lässt sich die Tafel nicht drucken.",
                            "Kopfzeile darf höchstens 40 Zeichen lang sein.",
                            "Das Logo fehlt."] }
    end

    it "names the fields as the form does" do
      page = tab

      expect(page).to have_css("li", text: "„Worum es geht“ fehlt. Ohne diesen Text lässt sich " \
                                           "die Tafel nicht drucken.")
      expect(page).to have_css("li", text: "„Kopfzeile“ darf höchstens 40 Zeichen lang sein.")
      expect(page).to have_css("li", text: "Das Logo fehlt.")
    end
  end

  describe "texts of a generated foil" do
    let(:tafel_source) { "foil" }
    let(:path) { mitmachbox_tafel_design_adm_projekts_phase_path(projekt_phase) }

    it "edits the texts of the foil, while look and colours come from the Dauertafel" do
      page = tab

      expect(page).to have_field("content[headline]", with: "Neuer Marktplatz")
      expect(page).to have_css("form#mitmachbox_tafel_design")
      expect(page).to have_text(t_tafel("foil.look_hint"))
      expect(page).to have_link(href: adm_mitmachbox_dauertafel_path)
      expect(page).not_to have_field("brand_colors[primary]")
      expect(page).not_to have_css("input[name=style_direction]")
      expect(page).not_to have_field(t_tafel("upload.file"), type: "file", visible: :all)
    end

    it "saves only the texts" do
      patch path, params: { content: { platform_header: "Stadt", headline: "Folie", thema: "Thema",
                                       leitfragen: ["Eins?"] } }

      attributes = updated_with
      expect(attributes.keys).to eq [:content]
      expect(attributes[:content]).to include(headline: "Folie", leitfragen: ["Eins?"])
      expect(response).to redirect_to(tab_path)
      expect(flash[:notice]).to eq "Gespeichert."
    end

    it "shows a refusal of the texts with the typed values" do
      allow(projects).to receive(:update)
        .and_raise(platform_error("invalid_content", "Die Texte passen nicht.",
                                  details: { "errors" => ["zu lang"] }))

      patch path, params: { content: { headline: "Getippt" } }

      page = Capybara.string(response.body)
      expect(page).to have_text("Die Texte passen nicht.")
      expect(page).to have_field("content[headline]", with: "Getippt")
    end

    it "shows the foil upload once an own foil is chosen, the generated foil stays until a PDF passes" do
      get tab_path, params: { choose: "upload" }
      page = Capybara.string(response.body)

      expect(page).to have_checked_field(t_tafel("foil.upload"))
      expect(page).to have_field(t_tafel("upload.file"), type: "file", visible: :all)
      expect(page).to have_text(t_tafel("upload.pending_foil"))
      expect(page).not_to have_field("content[headline]")
    end

    it "shows the upload without a request while no foil is stored, which the platform would refuse" do
      patch mitmachbox_tafel_source_adm_projekts_phase_path(projekt_phase), params: { foil_source: "upload" }

      expect(projects).not_to have_received(:update)
      expect(response).to redirect_to(mitmachbox_tafel_adm_projekts_phase_path(projekt_phase,
                                                                               choose: "upload"))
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

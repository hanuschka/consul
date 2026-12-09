require "rails_helper"

# The instance page /adm/mitmachbox, tab Dauertafel: the organisation's fixed
# plate, designed or uploaded as a finished PDF, with its preview, the print
# PDF and the template for agencies. The platform renders and checks; Consul
# edits and proxies.
describe "Adm Mitmachbox instance Dauertafel", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:style_directions) do
    [{ "key" => "klar", "label" => "Klar", "description" => "Ruhig und sachlich" },
     { "key" => "karte", "label" => "Karte", "description" => "Mit Stadtplan" }]
  end
  let(:limits) { { "kopfzeile" => 40, "claim" => 60, "strip_logos" => 4 } }
  let(:plate) do
    {
      "id" => 1,
      "source" => "design",
      "design" => { "template" => "klar", "logo_asset_id" => 11, "strip_logo_asset_ids" => [12],
                    "palette" => { "accent" => "#336699" }, "fonts" => {}, "blocks" => [] },
      "brand_colors" => { "primary" => "#336699", "secondary" => nil },
      "content" => { "kopfzeile" => "Stadt Beispiel", "claim" => "Ihre Meinung zählt" },
      "palette" => { "accent" => "#336699", "paper" => "#fafafa" },
      "plate_printed_at" => nil,
      "plate_changed_since_print" => false,
      "foil_project_count" => 0,
      "assets" => { "11" => "/media/11/logo.png", "12" => "/media/12/partner.png", "13" => "/media/13/alt.png" },
      "plate_upload" => nil,
      "plate_palette" => nil,
      "field_color" => nil,
      "design_errors" => [],
      "print_warnings" => [],
      "geometry" => { "width" => 420 },
      "style_directions" => style_directions,
      "limits" => limits
    }
  end
  let(:options) { { "geometry" => { "width" => 420 }, "style_directions" => style_directions, "limits" => limits } }
  let(:dauertafel) do
    instance_double(Mitmachbox::Resources::Dauertafel,
                    find: plate, options: options, update: plate, plate_pdf: "%PDF-1.4 plate",
                    template_pdf: "%PDF-1.4 template", plate_png: "\x89PNG preview".b,
                    style_png: "\x89PNG card".b, upload_plate: plate,
                    delete_plate_upload: plate, upload_asset: plate.merge("asset_id" => 14), delete_asset: plate)
  end
  let(:client) { instance_double(Mitmachbox::Client, dauertafel: dauertafel) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def t_page(key, **options)
    I18n.t("adm.mitmachbox_instance.dauertafel.#{key}", locale: :de, **options)
  end

  def t_tafel(key, **options)
    I18n.t("adm.projekts.phases.mitmachbox_tafel.#{key}", locale: :de, **options)
  end

  def t_error(key, **options)
    I18n.t("adm.projekts.mitmachbox.errors.#{key}", locale: :de, **options)
  end

  def tab_path(source)
    adm_mitmachbox_dauertafel_path(source: source)
  end

  def page_body(**params)
    get adm_mitmachbox_dauertafel_path(params)
    Capybara.string(response.body)
  end

  # The numbered headings of the sections left of the preview.
  def section_titles(page)
    page.all(".kern-col-md-7 legend, .kern-col-md-7 h2").map { |heading| heading.text.strip }
  end

  # The picture upload form for one role, found by its hidden role field.
  def asset_form(page, role)
    page.all("form[action='#{adm_mitmachbox_dauertafel_assets_path}']").find do |form|
      form.has_css?("input[name='role'][value='#{role}']", visible: :all)
    end
  end

  def upload_file(content, name:, type:)
    file = Tempfile.new(["upload", File.extname(name)])
    file.binmode
    file.write(content)
    file.rewind
    Rack::Test::UploadedFile.new(file.path, type, true, original_filename: name)
  end

  def pdf_file(content = "%PDF", name: "platte.pdf")
    upload_file(content, name: name, type: "application/pdf")
  end

  def png_file(name = "logo.png")
    Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/logo_header.png"), "image/png", true,
                                 original_filename: name)
  end

  describe "without a Dauertafel" do
    before do
      allow(dauertafel).to receive(:find).and_return(nil)
      set_setting("org_name", "Stadt Musterstadt")
      set_setting("brand_color", "#AA0000")
    end

    it "says so and prefills the design form from the instance" do
      page = page_body

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_page("none"))
      expect(page).to have_field("dauertafel[kopfzeile]", with: "Stadt Musterstadt")
      expect(page).to have_field("dauertafel[primary]", with: "#aa0000")
      expect(page).to have_checked_field("dauertafel_template_klar", visible: :all)
      expect(page).to have_unchecked_field("dauertafel_template_karte", visible: :all)
      expect(page).to have_css("input[name='dauertafel[kopfzeile]'][maxlength='40']")
    end

    it "offers design and upload as tabs, design shown, none marked as in force" do
      page = page_body

      expect(page).to have_css("nav.adm-tabs a.adm-tab.active[aria-current='page'][href='#{tab_path('design')}']",
                               text: t_page("source.design"))
      expect(page).to have_css("nav.adm-tabs a.adm-tab:not(.active)[href='#{tab_path('upload')}']",
                               text: t_page("source.upload"))
      expect(page).not_to have_css(".mmb-instance-tab-badge")
      expect(page).not_to have_field("source")
      expect(page).not_to have_css(".mmb-instance-source-note")
    end

    it "shows the upload form when the upload tab is chosen" do
      page = page_body(source: "upload")

      expect(page).to have_css("nav.adm-tabs a.adm-tab.active[href='#{tab_path('upload')}']")
      expect(page).to have_css("button", text: t_page("upload.submit"))
      expect(page).not_to have_field("dauertafel[kopfzeile]")
    end

    it "offers the template for agencies, but no plate PDF, no preview and no picture upload" do
      page = page_body

      expect(page).to have_css("a[href='#{adm_mitmachbox_dauertafel_template_pdf_path}']", text: t_page("template_pdf"))
      expect(page).not_to have_css("a", text: t_page("plate_pdf"))
      expect(page).not_to have_css("img[src^='#{adm_mitmachbox_dauertafel_preview_path}']")
      expect(page).to have_text(t_page("assets.save_first"))
      expect(page).not_to have_css("form[action='#{adm_mitmachbox_dauertafel_assets_path}']")
    end

    it "takes the templates and limits from the options" do
      page_body

      expect(dauertafel).to have_received(:options)
    end
  end

  describe "an existing designed Dauertafel" do
    it "shows template, palette, Kopfzeile, Claim and brand colours with the platform's limits" do
      page = page_body

      expect(response).to have_http_status(:ok)
      expect(page).not_to have_text(t_page("none"))
      expect(page).to have_checked_field("dauertafel_template_klar", visible: :all)
      expect(page).to have_text("Klar")
      expect(page).to have_text("Mit Stadtplan")
      expect(page).to have_text(t_page("fields.palette"))
      expect(page).to have_css(".mmb-instance-palette [title='#336699']")
      expect(page).to have_css(".mmb-instance-palette [title='#fafafa']")
      expect(page).to have_css("input[name='dauertafel[kopfzeile]'][maxlength='40'][value='Stadt Beispiel']")
      expect(page).to have_css("input[name='dauertafel[claim]'][maxlength='60'][value='Ihre Meinung zählt']")
      expect(page).to have_field("dauertafel[primary]", with: "#336699")
      expect(page).to have_field("dauertafel[secondary]", with: "")
      expect(dauertafel).not_to have_received(:options)
    end

    it "shows the preview from the preview action with a fallback text and a cache buster" do
      page = page_body
      image = page.find("img.mmb-instance-preview", visible: :all)

      expect(image[:src]).to start_with("#{adm_mitmachbox_dauertafel_preview_path}?v=")
      expect(image[:onerror]).to be_present
      expect(page).to have_css("p[hidden]", text: t_tafel("preview.unavailable"), visible: :all)
    end

    it "changes the cache buster when the saved state changes" do
      first = page_body.find("img.mmb-instance-preview", visible: :all)[:src]
      plate["content"] = { "kopfzeile" => "Anders" }
      second = page_body.find("img.mmb-instance-preview", visible: :all)[:src]

      expect(first).not_to eq second
    end

    it "takes the platform's updated_at as cache buster when it sends one" do
      plate["updated_at"] = "2026-11-30T10:00:00Z"

      image = page_body.find("img.mmb-instance-preview", visible: :all)

      expect(image[:src]).to eq adm_mitmachbox_dauertafel_preview_path(v: "2026-11-30T10:00:00Z")
    end

    it "says when the plate changed since the last print" do
      expect(page_body).not_to have_text(t_page("changed_since_print"))

      plate["plate_changed_since_print"] = true

      expect(page_body).to have_text(t_page("changed_since_print"))
    end

    it "offers the print file with its hint and the template for agencies in the print section" do
      section = page_body.find("section.mmb-instance-print")

      expect(section).to have_css("h2", text: t_page("print"))
      expect(section).to have_css("a[href='#{adm_mitmachbox_dauertafel_plate_pdf_path}']", text: t_page("plate_pdf"))
      expect(section).to have_text(t_page("plate_pdf_text"))
      expect(section).to have_css("a[href='#{adm_mitmachbox_dauertafel_template_pdf_path}']", text: t_page("template_pdf"))
    end

    it "puts the print section below the form, not with the preview" do
      page = page_body

      expect(page).to have_css(".kern-col-md-7 section.mmb-instance-print")
      expect(page).not_to have_css(".kern-col-md-5 section.mmb-instance-print")
    end

    it "marks the design tab as in force and offers no switch while it is shown" do
      page = page_body

      expect(page).to have_css("a.adm-tab[href='#{tab_path('design')}'] .mmb-instance-tab-badge",
                               text: t_page("source.current"))
      expect(page).not_to have_css("a.adm-tab[href='#{tab_path('upload')}'] .mmb-instance-tab-badge")
      expect(page).not_to have_css(".mmb-instance-source-note")
    end

    it "offers no switch on the upload tab before a plate is uploaded" do
      page = page_body(source: "upload")

      expect(page).not_to have_css(".mmb-instance-source-note")
      expect(page).to have_text(t_page("upload.hint"))
    end

    it "offers to switch back to the design when the uploaded plate is in force" do
      plate["source"] = "upload"
      plate["plate_upload"] = { "filename" => "platte.pdf" }

      page = page_body(source: "design")
      note = page.find(".mmb-instance-source-note")

      expect(page).to have_css("a.adm-tab[href='#{tab_path('upload')}'] .mmb-instance-tab-badge")
      expect(note).to have_text(t_page("source.in_force_upload"))
      expect(note).to have_css("form[action='#{adm_mitmachbox_dauertafel_path}'] input[name='source'][value='design']",
                               visible: :all)
      expect(note).to have_css("button", text: t_page("source.use_design"))
    end

    it "offers to use an uploaded plate while the design is in force" do
      plate["plate_upload"] = { "filename" => "platte.pdf" }

      note = page_body(source: "upload").find(".mmb-instance-source-note")

      expect(note).to have_text(t_page("source.in_force_design"))
      expect(note).to have_css("input[name='source'][value='upload']", visible: :all)
      expect(note).to have_css("button", text: t_page("source.use_upload"))
    end

    it "numbers the sections like the Tafel tab of a phase" do
      expect(section_titles(page_body)).to eq [
        "1. #{t_page('fields.brand_colors')}", "2. #{t_page('fields.template')}", "3. #{t_page('assets.title')}",
        "4. #{t_page('fields.texts')}", "5. #{t_page('print')}"
      ]
    end

    it "joins every field to the one empty design form, which saves with the save hint" do
      page = page_body
      form = page.find("form#mmb-instance-dauertafel-design", visible: :all)

      expect(form).not_to have_css("input[type='text'], input[type='radio']", visible: :all)
      %w[dauertafel_primary dauertafel_secondary dauertafel_template_klar dauertafel_kopfzeile dauertafel_claim].each do |id|
        expect(page.find("##{id}", visible: :all)["form"]).to eq "mmb-instance-dauertafel-design"
      end
      expect(page.find("button[form='mmb-instance-dauertafel-design']")).to have_text(t_page("save"))
      expect(page).to have_text(t_page("save_hint"))
    end

    it "shows every style as a card the platform draws, loaded once the accordion opens" do
      page = page_body
      cards = page.all("img[data-adm--mitmachbox-tafel-target='card']", visible: :all)

      expect(cards.size).to eq 2
      expect(cards.first["data-src"]).to start_with(adm_mitmachbox_dauertafel_style_preview_path(style: "klar"))
      expect(cards.first["data-src"]).to include("v=")
      expect(cards.first[:src]).to be_nil
      expect(page).to have_css("details[data-action='toggle->adm--mitmachbox-tafel#loadCards']")
      expect(page).to have_css("[data-controller='adm--mitmachbox-tafel'] #dauertafel_template_karte" \
                               "[data-adm--mitmachbox-tafel-target='style']", visible: :all)
    end

    it "loads new cards after a save of colours, texts or pictures, not of the style" do
      first = page_body.all("img[data-adm--mitmachbox-tafel-target='card']", visible: :all).first["data-src"]
      plate["design"]["template"] = "karte"
      same = page_body.all("img[data-adm--mitmachbox-tafel-target='card']", visible: :all).first["data-src"]
      plate["brand_colors"]["primary"] = "#aa0000"
      changed = page_body.all("img[data-adm--mitmachbox-tafel-target='card']", visible: :all).first["data-src"]

      expect(same).to eq first
      expect(changed).not_to eq first
    end

    it "gives the preview the targets that show an unsaved style's card" do
      page = page_body

      expect(page).to have_css("img.mmb-instance-preview[data-adm--mitmachbox-tafel-target='preview']", visible: :all)
      expect(page).to have_css("p[data-adm--mitmachbox-tafel-target='previewNote'][hidden]",
                               text: t_page("unsaved_style"), visible: :all)
    end

    it "lists design errors and print warnings escaped" do
      plate["design_errors"] = ["<b>Kopfzeile fehlt.</b>"]
      plate["print_warnings"] = ["Logo „<i>x</i>“ wird im Druck unscharf"]

      get adm_mitmachbox_dauertafel_path

      expect(response.body).to include("&lt;b&gt;Kopfzeile fehlt.&lt;/b&gt;")
      expect(response.body).to include("&lt;i&gt;x&lt;/i&gt;")
      expect(response.body).not_to include("<b>Kopfzeile")
    end

    it "gives logo, picture and logo strip a row each, the unused pictures too, with remove buttons" do
      page = page_body

      expect(page).to have_css(".mmb-instance-assets p.kern-label", text: t_page("assets.logo"))
      expect(page).to have_css(".mmb-instance-assets p.kern-label", text: t_page("assets.strip_title"))
      expect(page).to have_css(".mmb-instance-assets li", text: t_page("assets.strip_item", n: 1))
      expect(page).to have_css(".mmb-instance-assets p.kern-label", text: t_page("assets.unused_title"))
      expect(page).to have_css(".mmb-instance-assets li", text: t_page("assets.unused_item", n: 1))
      [11, 12, 13].each do |asset_id|
        expect(page).to have_css("form[action='#{adm_mitmachbox_dauertafel_asset_path(asset_id)}']")
      end
    end

    it "offers one upload per row: replace the logo, upload a picture, add a strip logo" do
      page = page_body

      expect(asset_form(page, "logo")).to have_css("button", text: t_page("assets.replace_logo"))
      expect(asset_form(page, "image")).to have_css("button", text: t_page("assets.upload_image"))
      expect(asset_form(page, "strip_logo")).to have_css("button", text: t_page("assets.add_strip_logo"))
      expect(page).to have_text(t_page("assets.strip_hint", count: 4))
    end

    it "guards every picture upload with Stimulus" do
      forms = page_body.all("form[action='#{adm_mitmachbox_dauertafel_assets_path}']")

      expect(forms.size).to eq 3
      forms.each do |form|
        expect(form["data-controller"]).to eq "adm--mitmachbox-submit-guard"
        expect(form["data-adm--mitmachbox-submit-guard-busy-text-value"]).to eq t_page("assets.uploading")
      end
    end

    it "offers no strip logo once the strip is full" do
      plate["design"]["strip_logo_asset_ids"] = [12, 13, 15, 16]

      page = page_body

      expect(asset_form(page, "strip_logo")).to be_nil
      expect(page).to have_css(".mmb-instance-assets li", text: t_page("assets.strip_item", n: 4))
    end

    it "escapes what the platform sends" do
      plate["content"] = { "kopfzeile" => "<script>k</script>", "claim" => "\"><b>c</b>" }
      style_directions.first["label"] = "<b>Klar</b>"
      style_directions.first["description"] = "<i>Ruhig</i>"

      get adm_mitmachbox_dauertafel_path

      expect(response.body).not_to include("<script>k</script>")
      expect(response.body).not_to include("<b>c</b>")
      expect(response.body).not_to include("<b>Klar</b>")
      expect(response.body).not_to include("<i>Ruhig</i>")
    end

    it "never answers 500 for malformed values" do
      plate.replace(
        "source" => { "a" => 1 }, "design" => "klar", "brand_colors" => ["#336699"],
        "content" => { "kopfzeile" => { "a" => 1 }, "claim" => [1] }, "palette" => ["#fff"],
        "plate_changed_since_print" => "yes", "assets" => [11, 12], "plate_upload" => "x",
        "design_errors" => "x", "print_warnings" => { "a" => 1 }, "style_directions" => "x",
        "limits" => { "kopfzeile" => { "a" => 1 }, "claim" => "60", "strip_logos" => [4] }, "updated_at" => { "a" => 1 }
      )

      page_body

      expect(response).to have_http_status(:ok)

      plate.replace("limits" => "x", "palette" => { "accent" => "red; background: url(x)" },
                    "design" => { "template" => 5, "logo_asset_id" => "11", "strip_logo_asset_ids" => "12" },
                    "plate_upload" => { "warnings" => "x", "byte_size" => "big", "filename" => { "a" => 1 } },
                    "source" => "upload")

      page = page_body

      expect(response).to have_http_status(:ok)
      expect(page).not_to have_css(".mmb-instance-palette [title]")
    end

    it "shows a malformed answer of the options as empty" do
      allow(dauertafel).to receive(:find).and_return(nil)
      allow(dauertafel).to receive(:options).and_return("x")

      page_body

      expect(response).to have_http_status(:ok)
    end

    it "shows unavailable when the platform cannot be reached" do
      allow(dauertafel).to receive(:find).and_raise(Mitmachbox::ConnectionError, "down")

      page = page_body

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(I18n.t("adm.mitmachbox_instance.unavailable", locale: :de))
      expect(page).to have_css("nav.adm-menu li.active", text: I18n.t("adm.mitmachbox_instance.pages.dauertafel", locale: :de))
    end

    it "shows the form with the options' templates when the options cannot be read" do
      allow(dauertafel).to receive(:find).and_return(nil)
      allow(dauertafel).to receive(:options).and_raise(Mitmachbox::ConnectionError, "down")

      page_body

      expect(response).to have_http_status(:ok)
    end
  end

  describe "saving the design" do
    let(:form) do
      { template: "karte", kopfzeile: " Neue Kopfzeile ", claim: "", primary: "#112233", secondary: "",
        palette: "x", logo_asset_id: "99" }
    end

    it "sends only the permitted keys, keeps the pictures of the design and flashes saved" do
      patch adm_mitmachbox_dauertafel_path, params: { dauertafel: form, source_extra: "x" }

      expect(dauertafel).to have_received(:update).with(
        design: { template: "karte", logo_asset_id: 11, strip_logo_asset_ids: [12] },
        brand_colors: { primary: "#112233", secondary: nil },
        content: { kopfzeile: "Neue Kopfzeile", claim: "" }
      )
      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
      expect(flash[:notice]).to eq t_page("saved")
    end

    it "clears the brand colours when both are blank" do
      patch adm_mitmachbox_dauertafel_path, params: { dauertafel: form.merge(primary: " ", secondary: "") }

      expect(dauertafel).to have_received(:update).with(hash_including(brand_colors: nil))
    end

    it "creates a Dauertafel with the template alone in the design" do
      allow(dauertafel).to receive(:find).and_return(nil)

      patch adm_mitmachbox_dauertafel_path, params: { dauertafel: form }

      expect(dauertafel).to have_received(:update).with(hash_including(design: { template: "karte" }))
    end

    it "sends no texts when the form has none (an uploaded plate)" do
      patch adm_mitmachbox_dauertafel_path, params: { dauertafel: { template: "klar", primary: "#112233" } }

      expect(dauertafel).to have_received(:update).with(
        design: { template: "klar", logo_asset_id: 11, strip_logo_asset_ids: [12] },
        brand_colors: { primary: "#112233", secondary: nil }
      )
    end

    it "re-renders with 422, the typed values and the platform's reasons in German on dauertafel_invalid" do
      allow(dauertafel).to receive(:update).and_raise(
        Mitmachbox::ValidationError.new(api_code: "dauertafel_invalid", http_status: 422,
                                        details: { "errors" => ["Kopfzeile fehlt.", "<b>Logo fehlt.</b>"] })
      )

      patch adm_mitmachbox_dauertafel_path, params: { dauertafel: form.merge(claim: "Mein <Claim>") }
      page = Capybara.string(response.body)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(page).to have_text(t_error("dauertafel_invalid_plain"))
      expect(page).to have_css("li", text: "Kopfzeile fehlt.")
      expect(page).to have_css("li", text: "<b>Logo fehlt.</b>")
      expect(response.body).not_to include("<b>Logo fehlt.</b>")
      expect(page).to have_field("dauertafel[kopfzeile]", with: "Neue Kopfzeile")
      expect(page).to have_field("dauertafel[claim]", with: "Mein <Claim>")
      expect(page).to have_field("dauertafel[primary]", with: "#112233")
      expect(page).to have_checked_field("dauertafel_template_karte", visible: :all)
    end

    it "re-renders with 422 and the German text on tafel_text_overflow" do
      allow(dauertafel).to receive(:update)
        .and_raise(Mitmachbox::ValidationError.new(api_code: "tafel_text_overflow", http_status: 422))

      patch adm_mitmachbox_dauertafel_path, params: { dauertafel: form }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(Capybara.string(response.body)).to have_text(t_error("tafel_text_overflow"))
      expect(Capybara.string(response.body)).to have_field("dauertafel[kopfzeile]", with: "Neue Kopfzeile")
    end

    it "re-renders with 422 on invalid_brand_colors and reads malformed details without a 500" do
      allow(dauertafel).to receive(:update).and_raise(
        Mitmachbox::ValidationError.new(api_code: "invalid_brand_colors", http_status: 422, details: "x")
      )

      patch adm_mitmachbox_dauertafel_path, params: { dauertafel: form.merge(primary: "rot") }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(Capybara.string(response.body)).to have_text(t_error("invalid_brand_colors"))
      expect(Capybara.string(response.body)).to have_field("dauertafel[primary]", with: "rot")
    end

    it "returns to the tab with the German alert when the platform is down" do
      allow(dauertafel).to receive(:update).and_raise(Mitmachbox::ConnectionError, "down")

      patch adm_mitmachbox_dauertafel_path, params: { dauertafel: form }

      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
      expect(flash[:alert]).to eq t_error("connection")
    end
  end

  describe "choosing the source" do
    it "only changes the view when there is no uploaded plate yet" do
      patch adm_mitmachbox_dauertafel_path, params: { source: "upload" }

      expect(dauertafel).not_to have_received(:update)
      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path(source: "upload"))
    end

    it "saves the source when the plate is there" do
      plate["plate_upload"] = { "filename" => "platte.pdf" }

      patch adm_mitmachbox_dauertafel_path, params: { source: "upload" }

      expect(dauertafel).to have_received(:update).with(source: "upload")
      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
    end

    it "saves the switch back to the design" do
      plate["source"] = "upload"

      patch adm_mitmachbox_dauertafel_path, params: { source: "design" }

      expect(dauertafel).to have_received(:update).with(source: "design")
    end

    it "ignores a source the platform does not know" do
      patch adm_mitmachbox_dauertafel_path, params: { source: "foil" }

      expect(dauertafel).not_to have_received(:update)
      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
    end
  end

  describe "uploading a finished plate" do
    it "sends the PDF to the platform's check and returns to the tab" do
      sent = nil
      allow(dauertafel).to receive(:upload_plate) do |file:, filename:|
        sent = { bytes: file.read, filename: filename }
        plate
      end

      post adm_mitmachbox_dauertafel_upload_path, params: { file: pdf_file("%PDF-1.4 x") }

      expect(sent).to eq(bytes: "%PDF-1.4 x", filename: "platte.pdf")
      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
    end

    it "guards the submit with Stimulus, as the check takes up to two minutes" do
      form = page_body(source: "upload").find("form[action='#{adm_mitmachbox_dauertafel_upload_path}'][method='post']")

      expect(form["data-controller"]).to eq "adm--mitmachbox-submit-guard"
      expect(form["data-adm--mitmachbox-submit-guard-busy-text-value"]).to eq t_page("upload.checking")
    end

    it "shows the check report with bleed, conversion and the warnings escaped" do
      plate["source"] = "upload"
      plate["plate_upload"] = {
        "filename" => "<b>platte</b>.pdf", "byte_size" => 2_048_000, "bleed" => false, "converted" => true,
        "warnings" => ["<script>alert(1)</script> Schrift klein", { "x" => 1 }], "checked_at" => "2026-11-30T09:00:00Z"
      }

      page = page_body

      expect(page).to have_text(t_page("upload.report"))
      expect(page).to have_text(t_tafel("upload.bleed_no"))
      expect(page).to have_text(t_tafel("upload.converted"))
      expect(page).to have_css("li", text: "<script>alert(1)</script> Schrift klein")
      expect(response.body).not_to include("<script>alert(1)</script>")
      expect(response.body).not_to include("<b>platte</b>")
      expect(page).to have_css("button", text: t_page("upload.remove"))
    end

    it "says the plate has bleed when the check found it" do
      plate["source"] = "upload"
      plate["plate_upload"] = { "filename" => "platte.pdf", "bleed" => true, "converted" => false, "warnings" => [] }

      page = page_body

      expect(page).to have_text(t_tafel("upload.bleed_yes"))
      expect(page).not_to have_text(t_tafel("upload.converted"))
    end

    it "offers the style and colours for the foils once a plate is uploaded, without the texts" do
      plate["source"] = "upload"
      plate["plate_upload"] = { "filename" => "platte.pdf" }

      page = page_body

      expect(page).to have_checked_field("dauertafel_template_klar", visible: :all)
      expect(page).to have_field("dauertafel[primary]")
      expect(page).not_to have_field("dauertafel[kopfzeile]")
      expect(page).not_to have_css("img[data-adm--mitmachbox-tafel-target='card']", visible: :all)
      expect(page).to have_text(t_page("save_hint_upload"))
    end

    it "numbers the sections of an uploaded plate and offers only the logo for the foils" do
      plate["source"] = "upload"
      plate["plate_upload"] = { "filename" => "platte.pdf" }

      page = page_body

      expect(section_titles(page)).to eq [
        "1. #{t_page('upload.title')}", "2. #{t_page('fields.foil_style')}", "3. #{t_page('fields.brand_colors')}",
        "4. #{t_page('assets.logo')}", "5. #{t_page('print')}"
      ]
      expect(page.all("form[action='#{adm_mitmachbox_dauertafel_assets_path}']").size).to eq 1
      expect(page).to have_text(t_page("assets.logo_hint_upload"))
    end

    it "answers upload_busy with its German alert" do
      allow(dauertafel).to receive(:upload_plate)
        .and_raise(Mitmachbox::ApiError.new(api_code: "upload_busy", http_status: 503))

      post adm_mitmachbox_dauertafel_upload_path, params: { file: pdf_file }

      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
      expect(flash[:alert]).to eq t_error("upload_busy")
    end

    it "answers a timeout with the German note to look whether the plate arrived" do
      allow(dauertafel).to receive(:upload_plate).and_raise(Mitmachbox::ConnectionError, "Net::ReadTimeout")

      post adm_mitmachbox_dauertafel_upload_path, params: { file: pdf_file }

      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
      expect(flash[:alert]).to eq t_page("upload.lost")
    end

    it "answers a gateway timeout the same way" do
      allow(dauertafel).to receive(:upload_plate).and_raise(Mitmachbox::ApiError.new(http_status: 504))

      post adm_mitmachbox_dauertafel_upload_path, params: { file: pdf_file }

      expect(flash[:alert]).to eq t_page("upload.lost")
    end

    it "shows a refused file with the platform's message" do
      allow(dauertafel).to receive(:upload_plate).and_raise(
        Mitmachbox::ValidationError.new(api_code: "invalid_file", http_status: 422, api_message: "Die PDF hat zwei Seiten.")
      )

      post adm_mitmachbox_dauertafel_upload_path, params: { file: pdf_file }

      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
      expect(flash[:alert]).to include("Die PDF hat zwei Seiten.")
    end

    it "refuses a file that is not a PDF before the platform is asked, and stays on the page" do
      [["platte.png", "image/png"], ["platte.pdf", "image/png"], ["platte", "application/pdf"]].each do |name, type|
        post adm_mitmachbox_dauertafel_upload_path, params: { file: upload_file("x", name: name, type: type) }
        page = Capybara.string(response.body)

        expect(response).to have_http_status(:unprocessable_entity)
        expect(page).to have_text(t_tafel("upload.wrong_type"))
        expect(page).to have_css("button", text: t_page("upload.submit"))
      end

      expect(dauertafel).not_to have_received(:upload_plate)
    end

    it "judges a PDF by its extension when the browser declares no specific type" do
      post adm_mitmachbox_dauertafel_upload_path,
           params: { file: upload_file("%PDF", name: "PLATTE.PDF", type: "application/octet-stream") }

      expect(dauertafel).to have_received(:upload_plate).with(file: anything, filename: "PLATTE.PDF")
      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
    end

    it "refuses a request without a file before the platform is asked" do
      post adm_mitmachbox_dauertafel_upload_path

      expect(response).to have_http_status(:unprocessable_entity)
      expect(dauertafel).not_to have_received(:upload_plate)
    end

    it "removes the uploaded plate" do
      delete adm_mitmachbox_dauertafel_upload_path

      expect(dauertafel).to have_received(:delete_plate_upload)
      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
      expect(flash[:notice]).to eq t_page("saved")
    end
  end

  describe "pictures" do
    it "uploads with the role and the pixel size, puts the new logo in the design and removes the old one" do
      sent = nil
      allow(dauertafel).to receive(:upload_asset) do |file:, filename:, role:, width:, height:|
        sent = { bytes: file.read.bytesize, filename: filename, role: role, width: width, height: height }
        plate.merge("asset_id" => 14)
      end

      post adm_mitmachbox_dauertafel_assets_path, params: { role: "logo", file: png_file }

      expected_size = MiniMagick::Image.open(Rails.root.join("spec/fixtures/files/logo_header.png").to_s).dimensions
      expect(sent).to eq(bytes: File.size(Rails.root.join("spec/fixtures/files/logo_header.png")), filename: "logo.png",
                         role: "logo", width: expected_size[0], height: expected_size[1])
      expect(dauertafel).to have_received(:update).with(
        design: { template: "klar", logo_asset_id: 14, strip_logo_asset_ids: [12] }
      )
      expect(dauertafel).to have_received(:delete_asset).with(11)
      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
      expect(flash[:notice]).to eq t_tafel("assets.uploaded")
    end

    it "adds a strip logo to the strip" do
      post adm_mitmachbox_dauertafel_assets_path, params: { role: "strip_logo", file: png_file }

      expect(dauertafel).to have_received(:update).with(
        design: { template: "klar", logo_asset_id: 11, strip_logo_asset_ids: [12, 14] }
      )
      expect(dauertafel).not_to have_received(:delete_asset)
    end

    it "sends an SVG without a pixel size" do
      allow(dauertafel).to receive(:upload_asset).and_return(plate.merge("asset_id" => 14))

      post adm_mitmachbox_dauertafel_assets_path,
           params: { role: "image", file: upload_file("<svg/>", name: "Bild.SVG", type: "image/svg+xml") }

      expect(dauertafel).to have_received(:upload_asset)
        .with(file: anything, filename: "Bild.SVG", role: "image", width: nil, height: nil)
      expect(dauertafel).to have_received(:update).with(
        design: { template: "klar", logo_asset_id: 11, image_asset_id: 14, strip_logo_asset_ids: [12] }
      )
    end

    it "accepts only PNG, JPG and SVG files" do
      [["bild.gif", "image/gif"], ["bild.pdf", "application/pdf"], ["bild", "image/png"]].each do |name, type|
        post adm_mitmachbox_dauertafel_assets_path,
             params: { role: "logo", file: upload_file("x", name: name, type: type) }

        expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
        expect(flash[:alert]).to eq t_page("assets.wrong_type")
      end

      expect(dauertafel).not_to have_received(:upload_asset)
    end

    it "accepts the extensions in any case" do
      post adm_mitmachbox_dauertafel_assets_path, params: { role: "logo", file: png_file("LOGO.JPEG") }

      expect(dauertafel).to have_received(:upload_asset).with(hash_including(filename: "LOGO.JPEG"))
    end

    it "refuses a role the platform does not know" do
      post adm_mitmachbox_dauertafel_assets_path, params: { role: "hero", file: png_file }

      expect(dauertafel).not_to have_received(:upload_asset)
      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
    end

    it "refuses a picture before the Dauertafel is saved" do
      allow(dauertafel).to receive(:find).and_return(nil)

      post adm_mitmachbox_dauertafel_assets_path, params: { role: "logo", file: png_file }

      expect(dauertafel).not_to have_received(:upload_asset)
      expect(flash[:alert]).to eq t_page("assets.save_first")
    end

    it "refuses a fifth strip logo before the platform is asked" do
      plate["design"]["strip_logo_asset_ids"] = [12, 13, 15, 16]

      post adm_mitmachbox_dauertafel_assets_path, params: { role: "strip_logo", file: png_file }

      expect(dauertafel).not_to have_received(:upload_asset)
      expect(flash[:alert]).to eq t_error("too_many_files")
    end

    it "answers too_many_files with the German alert" do
      allow(dauertafel).to receive(:upload_asset)
        .and_raise(Mitmachbox::ValidationError.new(api_code: "too_many_files", http_status: 422))

      post adm_mitmachbox_dauertafel_assets_path, params: { role: "logo", file: png_file }

      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
      expect(flash[:alert]).to eq t_error("too_many_files")
    end

    it "removes the uploaded file again when the design does not take it" do
      allow(dauertafel).to receive(:update)
        .and_raise(Mitmachbox::ValidationError.new(api_code: "dauertafel_invalid", http_status: 422))

      post adm_mitmachbox_dauertafel_assets_path, params: { role: "logo", file: png_file }

      expect(dauertafel).to have_received(:delete_asset).with(14)
      expect(dauertafel).not_to have_received(:delete_asset).with(11)
      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
      expect(flash[:alert]).to eq t_error("dauertafel_invalid_plain")
    end

    [
      ["a not found", -> { Mitmachbox::NotFoundError.new(http_status: 404, api_code: "not_found") }],
      ["an unnamed 4xx", -> { Mitmachbox::ApiError.new(http_status: 400) }],
      ["a conflict", -> { Mitmachbox::ConflictError.new(http_status: 409, api_code: "conflict") }]
    ].each do |name, error|
      it "removes the uploaded file again when the update is refused with #{name}" do
        allow(dauertafel).to receive(:update).and_raise(error.call)

        post adm_mitmachbox_dauertafel_assets_path, params: { role: "logo", file: png_file }

        expect(dauertafel).to have_received(:delete_asset).with(14)
      end
    end

    [
      ["a lost connection", -> { Mitmachbox::ConnectionError.new("timeout") }],
      ["a 500", -> { Mitmachbox::ApiError.new(http_status: 500) }],
      ["a 504", -> { Mitmachbox::ApiError.new(http_status: 504) }]
    ].each do |name, error|
      it "keeps the uploaded file when the update ends in #{name}, as the plate may reference it now" do
        allow(dauertafel).to receive(:update).and_raise(error.call)

        post adm_mitmachbox_dauertafel_assets_path, params: { role: "logo", file: png_file }

        expect(dauertafel).not_to have_received(:delete_asset)
        expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
        expect(flash[:alert]).to be_present
      end
    end

    it "takes a picture out of the design before removing it" do
      delete adm_mitmachbox_dauertafel_asset_path(11)

      expect(dauertafel).to have_received(:update)
        .with(design: { template: "klar", strip_logo_asset_ids: [12] }).ordered
      expect(dauertafel).to have_received(:delete_asset).with(11).ordered
      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
      expect(flash[:notice]).to eq t_tafel("assets.removed")
    end

    it "removes an unused picture without changing the design" do
      delete adm_mitmachbox_dauertafel_asset_path(13)

      expect(dauertafel).not_to have_received(:update)
      expect(dauertafel).to have_received(:delete_asset).with(13)
    end
  end

  describe "downloads" do
    it "sends the print file of the plate as an attachment" do
      get adm_mitmachbox_dauertafel_plate_pdf_path

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "application/pdf"
      expect(response.headers["Content-Disposition"]).to include("attachment").and include("dauertafel-platte.pdf")
      expect(response.body).to eq "%PDF-1.4 plate"
    end

    it "sends the template for agencies" do
      get adm_mitmachbox_dauertafel_template_pdf_path

      expect(response.media_type).to eq "application/pdf"
      expect(response.headers["Content-Disposition"]).to include("attachment").and include("dauertafel-vorlage.pdf")
      expect(response.body).to eq "%PDF-1.4 template"
    end

    it "returns to the tab with the platform's reasons when the plate cannot be printed" do
      allow(dauertafel).to receive(:plate_pdf).and_raise(
        Mitmachbox::ValidationError.new(api_code: "dauertafel_invalid", http_status: 422,
                                        details: { "errors" => ["Kopfzeile fehlt."] })
      )

      get adm_mitmachbox_dauertafel_plate_pdf_path

      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
      expect(flash[:alert]).to eq t_error("dauertafel_invalid", errors: "Kopfzeile fehlt.")
    end

    it "returns to the tab with the German alert when the PDF cannot be made" do
      allow(dauertafel).to receive(:template_pdf)
        .and_raise(Mitmachbox::ApiError.new(api_code: "pdf_unavailable", http_status: 503))

      get adm_mitmachbox_dauertafel_template_pdf_path

      expect(response).to redirect_to(adm_mitmachbox_dauertafel_path)
      expect(flash[:alert]).to eq t_error("file_unavailable")
    end

    it "sends the preview inline as PNG" do
      get adm_mitmachbox_dauertafel_preview_path(v: "abc")

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "image/png"
      expect(response.headers["Content-Disposition"]).to include("inline")
      expect(response.body.b).to eq "\x89PNG preview".b
    end

    it "answers the preview with 404 when the platform has no Dauertafel" do
      allow(dauertafel).to receive(:plate_png).and_raise(Mitmachbox::NotFoundError.new(http_status: 404))

      get adm_mitmachbox_dauertafel_preview_path

      expect(response).to have_http_status(:not_found)
      expect(response.body).to be_empty
    end

    it "sends a style card inline as PNG for the browser to keep" do
      get adm_mitmachbox_dauertafel_style_preview_path(style: "karte", v: "abc")

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "image/png"
      expect(response.headers["Content-Disposition"]).to include("inline")
      expect(response.headers["Cache-Control"]).to include("max-age=3600", "private")
      expect(response.body.b).to eq "\x89PNG card".b
      expect(dauertafel).to have_received(:style_png).with("karte")
    end

    it "answers a style card with 404 without a Dauertafel and 503 when the platform cannot draw it" do
      allow(dauertafel).to receive(:style_png).and_raise(Mitmachbox::NotFoundError.new(http_status: 404))
      get adm_mitmachbox_dauertafel_style_preview_path(style: "klar")
      expect(response).to have_http_status(:not_found)

      allow(dauertafel).to receive(:style_png)
        .and_raise(Mitmachbox::ApiError.new(api_code: "pdf_unavailable", http_status: 503))
      get adm_mitmachbox_dauertafel_style_preview_path(style: "klar")
      expect(response).to have_http_status(:service_unavailable)
    end

    it "answers the preview with 503 when the platform cannot render it" do
      allow(dauertafel).to receive(:plate_png)
        .and_raise(Mitmachbox::ApiError.new(api_code: "pdf_unavailable", http_status: 503))

      get adm_mitmachbox_dauertafel_preview_path

      expect(response).to have_http_status(:service_unavailable)
    end
  end

  it "marks Dauertafel current" do
    label = I18n.t("adm.mitmachbox_instance.pages.dauertafel", locale: :de)

    expect(page_body).to have_css("nav.adm-menu li.active", text: label)
  end

  it "shows the intro in the hint next to the title" do
    expect(page_body).to have_css(".adm-hint__text", text: t_page("intro"))
  end

  describe "a projekt manager" do
    before { login_as(create(:projekt_manager).user) }

    it "is refused for every action, the platform never asked" do
      get adm_mitmachbox_dauertafel_path
      expect(response).to redirect_to(root_path)

      patch adm_mitmachbox_dauertafel_path, params: { dauertafel: { template: "klar" } }
      expect(response).to redirect_to(root_path)

      post adm_mitmachbox_dauertafel_upload_path, params: { file: pdf_file }
      expect(response).to redirect_to(root_path)

      delete adm_mitmachbox_dauertafel_asset_path(11)
      expect(response).to redirect_to(root_path)

      get adm_mitmachbox_dauertafel_plate_pdf_path
      expect(response).to redirect_to(root_path)

      get adm_mitmachbox_dauertafel_preview_path
      expect(response).to redirect_to(root_path)

      expect(Mitmachbox::Client).not_to have_received(:new)
    end
  end

  it "shows the not-connected hint without a connection" do
    allow(Mitmachbox).to receive(:configured?).and_return(false)

    get adm_mitmachbox_dauertafel_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(I18n.t("adm.mitmachbox_instance.not_connected", locale: :de))
  end
end

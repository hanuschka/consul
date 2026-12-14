require "rails_helper"

# The graphics of the tab „Presse & Veröffentlichung“: the four social squares
# and the infographic (also in greyscale), as a download and as a preview.
describe "Project tab Presse & Veröffentlichung, graphics", type: :request do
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
      "kennzahlen" => [{ "value" => "5", "label" => "Vorschläge" }], "naechste_schritte" => "" }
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

  def graphic_path(variant, **options)
    press_graphic_adm_projekts_projekt_path(projekt, variant: variant, **options)
  end

  def page
    Capybara.string(response.body)
  end

  def stub_grover_error(error)
    allow(Grover).to receive(:new).and_return(instance_double(Grover).tap { |grover|
      allow(grover).to receive(:to_png).and_raise(error)
    })
  end

  describe "the download" do
    it "sends the PNG with its filename" do
      travel_to Time.zone.local(2026, 11, 30, 10) do
        get graphic_path("ergebnis")
      end

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "image/png"
      expect(response.body.b).to start_with "\x89PNG".b
      expect(response.headers["Content-Disposition"]).to include("attachment")
      expect(response.headers["Content-Disposition"]).to include("ergebnis-neue-bibliothek-2026-11-30.png")
    end

    it "sends the preview inline" do
      get graphic_path("kennzahl", preview: 1)

      expect(response).to have_http_status(:ok)
      expect(response.headers["Content-Disposition"]).to start_with("inline")
    end

    it "answers 404 for an unknown variant" do
      get graphic_path("tafel")

      expect(response).to have_http_status(:not_found)
      expect(Grover).not_to have_received(:new)
    end

    it "redirects with the reason when the variant is unavailable" do
      get graphic_path("weiter")

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq "„So geht es weiter“ ist noch leer."
      expect(Grover).not_to have_received(:new)
    end

    context "without saved figures" do
      let(:saved_content) { nil }

      it "redirects with no_figures" do
        get graphic_path("infografik")

        expect(response).to redirect_to(tab_path)
        expect(flash[:alert]).to eq "Es gibt noch keine gespeicherte Kennzahl."
      end
    end

    it "redirects naming the German field labels when a text overflows" do
      stub_grover_error(Grover::JavaScript::Error.new("press-overflow:headline,kennzahlen"))

      get graphic_path("ergebnis")

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq "Ein Text ist für die Grafik zu lang: Überschrift, Kennzahlen. Bitte kürzen."
    end

    it "names the parts of the participation graphic „Teilnahme“" do
      stub_grover_error(Grover::JavaScript::Error.new("press-overflow:count,unit,period"))

      get graphic_path("teilnahme")

      expect(flash[:alert]).to eq "Ein Text ist für die Grafik zu lang: Teilnahme. Bitte kürzen."
    end

    it "treats only preview=1 as a preview" do
      get graphic_path("kennzahl", preview: 0)

      expect(response.headers["Content-Disposition"]).to start_with("attachment")
    end

    it "redirects with graphics.unavailable when Chrome cannot render" do
      stub_grover_error(Grover::JavaScript::Error.new("Could not find Chrome (ver. 156.0.8078.47)."))

      get graphic_path("teilnahme")

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq "Die Grafik lässt sich gerade nicht erzeugen. Bitte später noch einmal versuchen."
    end

    it "answers a failed preview with a status instead of a page" do
      stub_grover_error(Grover::JavaScript::TimeoutError.new("Waiting failed"))
      get graphic_path("teilnahme", preview: 1)
      expect(response).to have_http_status(:service_unavailable)

      stub_grover_error(Grover::JavaScript::Error.new("press-overflow:headline"))
      get graphic_path("ergebnis", preview: 1)
      expect(response).to have_http_status(:unprocessable_entity)

      get graphic_path("weiter", preview: 1)
      expect(response).to have_http_status(:not_found)
    end

    it "lets a project manager download" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :manage, projekt: projekt, projekt_manager: manager)
      login_as(manager.user)

      get graphic_path("ergebnis")

      expect(response).to have_http_status(:ok)
    end

    it "refuses a manager who may only handle contributions" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :moderate, projekt: projekt, projekt_manager: manager)
      login_as(manager.user)

      get graphic_path("ergebnis")

      expect(response).to redirect_to(root_path)
      expect(Grover).not_to have_received(:new)
    end

    it "refuses a user without a role" do
      login_as(create(:user))

      get graphic_path("ergebnis")

      expect(response).to redirect_to(root_path)
      expect(Grover).not_to have_received(:new)
    end
  end

  describe "the sections on the tab" do
    it "lists the four social graphics and the two press graphics without rendering any" do
      get tab_path

      expect(response).to have_http_status(:ok)
      expect(Grover).not_to have_received(:new)

      social = page.find("#press-graphics")
      expect(social).to have_css("h2", text: "Bilder für Social Media")
      expect(social).to have_text("Vier quadratische Bilder (1080 × 1080 Pixel)")
      %w[Ergebnis Kennzahl Teilnahme].each { |name| expect(social).to have_css("h3", text: name) }
      expect(social).to have_css("h3", text: "So geht es weiter")

      press = page.find("#press-press-graphics")
      expect(press).to have_css("h2", text: "Grafiken für Presse und Amtsblatt")
      expect(press).to have_css("h3", text: "Infografik")
      expect(press).to have_css("h3", text: "Infografik in Graustufen")
    end

    it "links each available graphic for download outside Turbo and always shows its preview, loaded lazily" do
      get tab_path

      card = page.find("[data-press-graphic='ergebnis']")
      link = card.find("a", text: "Herunterladen")
      expect(link[:href]).to eq graphic_path("ergebnis")
      expect(link["data-turbo"]).to eq "false"

      preview = card.find("img")
      expect(preview[:loading]).to eq "lazy"
      expect(preview[:src]).to eq graphic_path("ergebnis", preview: 1)
      expect(card).not_to have_css("details")
      expect(page.find("[data-press-graphic='infografik']")).to have_css("img[loading='lazy']")
    end

    it "shows the reason instead of a link for an unavailable graphic" do
      get tab_path

      card = page.find("[data-press-graphic='weiter']")
      expect(card).to have_text("„So geht es weiter“ ist noch leer.")
      expect(card).not_to have_css("a", text: "Herunterladen")
      expect(card).not_to have_css("img", visible: :all)
    end

    it "shows the caption and the credit for the press graphics, escaped" do
      projekt.page.update!(title: "Park & Ride")
      set_setting("org_name", "Stadt <i>Beispiel</i>")

      get tab_path

      press = page.find("#press-press-graphics")
      expect(press).to have_text("Bildunterschrift")
      expect(press).to have_text("Ergebnisse der Beteiligung „Park & Ride“ (Grafik).")
      expect(press).to have_text("Bildnachweis")
      expect(press).to have_text("Grafik: Stadt <i>Beispiel</i>")
      expect(response.body).not_to include("<i>Beispiel</i>")
      expect(response.body).to include("Stadt &lt;i&gt;Beispiel&lt;/i&gt;")
    end

    it "shows no credit line without an instance name" do
      set_setting("org_name", "")

      get tab_path

      press = page.find("#press-press-graphics")
      expect(press).to have_text("Bildunterschrift")
      expect(press).not_to have_text("Bildnachweis")
      expect(press).not_to have_text("Grafik:")
    end
  end

  # I1: the participants come from the selected phases' own stats
  describe "the participation graphic „Teilnahme“" do
    def add_voting(order, participants)
      voting = create(:projekt_phase, :voting_phase, projekt: projekt, active: true, given_order: order,
                                                     phase_tab_name: "Abstimmung",
                                                     start_date: Date.new(2026, 10, 1), end_date: Date.new(2026, 10, 30))
      evaluation.projekt_phase_evaluations.create!(
        projekt_phase: voting, status: :completed,
        data: { "phase_id" => voting.id, "phase_type" => voting.type, "phase_title" => voting.title,
                "stats" => { "polls_count" => 1, "participants_count" => participants } }
      )
      voting
    end

    def teilnahme_html
      get graphic_path("teilnahme")
      Nokogiri::HTML(grover_calls.last[:html])
    end

    it "is offered for a poll-only project, counting people" do
      phase.update!(active: false)
      add_voting(2, 9)

      get tab_path

      card = page.find("[data-press-graphic='teilnahme']")
      expect(card).not_to have_text("Es gibt noch keine Teilnahme.")
      expect(card).to have_css("a", text: "Herunterladen")

      html = teilnahme_html
      expect(html.at_css(".pg-p-number").text.strip).to eq "9"
      expect(html.at_css(".pg-p-unit").text.strip).to eq "Menschen haben mitgemacht"
    end

    it "sums several phases as Teilnahmen" do
      add_voting(2, 9)

      html = teilnahme_html

      expect(html.at_css(".pg-p-number").text.strip).to eq "21"
      expect(html.at_css(".pg-p-unit").text.strip).to eq "Teilnahmen"
    end

    it "counts only the selected phase, with its own period" do
      voting = add_voting(2, 9)
      Press::Content.new(projekt).select_phases!([voting.id])

      html = teilnahme_html

      expect(html.at_css(".pg-p-number").text.strip).to eq "9"
      expect(html.at_css(".pg-p-unit").text.strip).to eq "Menschen haben mitgemacht"
      expect(html.at_css(".pg-p-period").text.strip).to eq "1. bis 30. Oktober 2026"
    end
  end
end

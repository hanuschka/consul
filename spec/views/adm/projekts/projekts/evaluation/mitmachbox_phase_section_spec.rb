require "rails_helper"

# The Mitmachbox section of the project evaluation, rendered from the stored
# shape of Mitmachbox::EvaluationStats in the three places it appears: the
# admin page (admin_tools), the public footer (none) and the PDF (pdf_mode).
describe "adm/projekts/projekts/evaluation/_mitmachbox_phase_section", type: :view do
  let(:partial) { "adm/projekts/projekts/evaluation/mitmachbox_phase_section" }
  let(:accent) { "#0E7490" }
  let(:shades) { ["#0E7490", "#0891B2", "#06B6D4", "#22D3EE", "#67E8F9", "#CFFAFE"] }
  let(:phase_id) { 31 }

  let(:question) do
    { "id" => 11, "position" => 1, "prompt" => "Wie gefällt Ihnen der Platz?", "question_type" => "single_choice",
      "required" => true, "answered" => 40, "reached" => 40, "open_answer_count" => 7,
      "options" => [
        { "id" => 111, "position" => 1, "label" => "Gut", "open_answer" => false, "count" => 30,
          "count_by_source" => { "device" => 20, "web" => 10 } },
        { "id" => 112, "position" => 2, "label" => "Schlecht", "open_answer" => false, "count" => 10,
          "count_by_source" => { "device" => 10, "web" => 0 } }
      ] }
  end
  let(:results) do
    { "version" => { "id" => 5, "version_number" => 2, "languages" => ["tr"] },
      "responses_total" => 40, "responses_total_by_source" => { "device" => 30, "web" => 10 },
      "daily" => { "from" => "2026-11-14", "to" => "2026-11-27", "counts" => [0] * 14 },
      "hourly" => [{ "hour" => "2026-11-10T09:00", "count" => 3 }, { "hour" => "2026-11-12T14:00", "count" => 2 },
                   { "hour" => "2026-11-27T10:00", "count" => 20 }, { "hour" => "2026-11-27T11:00", "count" => 15 }],
      "channels" => [{ "source" => "web", "location" => nil, "count" => 10 },
                     { "source" => "device", "location" => "Rathaus", "count" => 30 }],
      "languages" => [{ "language" => "de", "count" => 30 }, { "language" => "tr", "count" => 10 }],
      "questions" => [question] }
  end
  let(:report) do
    { "hourly" => { "time_zone" => "Europe/Berlin", "channels" => [
      { "source" => "device", "location" => "Rathaus", "counts" => [0] * 9 + [30] + [0] * 14 },
      { "source" => "web", "location" => nil, "counts" => [0] * 20 + [10] + [0] * 3 }
    ] }, "crosstabs" => [] }
  end
  let(:stats) do
    { "linked" => true, "published" => true, "survey_id" => 7, "responses_total" => 40, "responses_device" => 30,
      "responses_web" => 10, "places_count" => 1, "days_count" => 3, "languages_count" => 2, "open_text_count" => 7,
      "results" => results, "report" => report }
  end
  let(:phase) do
    { "phase_id" => phase_id, "phase_title" => "Marktplatz", "phase_type" => "ProjektPhase::MitmachboxPhase",
      "stats" => stats }
  end
  let(:extra) { {} }

  around { |example| I18n.with_locale(:de, &example) }

  def render_section(data = phase, **locals)
    render partial: partial, locals: { phase: data, accent_color: accent, accent_light_color: "#CFFAFE",
                                       accent_shades: shades }.merge(extra).merge(locals)
    Capybara.string(rendered)
  end

  def export_path
    mitmachbox_results_export_adm_projekts_phase_path(phase_id)
  end

  describe "the blocks" do
    let(:page) { render_section }

    it "shows the six tiles with the figures" do
      expect(page).to have_css(".phase-key-metrics-card", count: 6)
      expect(page).to have_css(".phase-key-metrics-card__label", text: "über Boxen")
      expect(page).to have_css(".phase-key-metrics-card__label", text: "Tage mit Antworten")
      expect(page).to have_css(".phase-key-metrics-card__label", text: "Freitexte")
      expect(page.find(".phase-key-metrics-card", text: "Erhebungsorte")).to have_css(".phase-key-metrics-card__value", text: "1")
    end

    it "draws the days of the whole run as a bar chart" do
      chart = page.find("[data-section='timeline'] [data-bar-chart]")

      expect(JSON.parse(chart["data-chart-labels"]).size).to eq 18
      expect(JSON.parse(chart["data-chart-labels"]).first).to include("10.11.")
      expect(JSON.parse(chart["data-chart-labels"]).last).to include("27.11.")
      expect(JSON.parse(chart["data-chart-values"])).to eq([3, 0, 2] + [0] * 14 + [35])
      expect(page.find("[data-section='timeline']")).to have_text "Verlauf der Antworten"
    end

    it "draws the places as a pie and a horizontal bar, labelled by place" do
      section = page.find("[data-section='channels']")
      pie = section.find("[data-pie-chart]")
      bar = section.find("[data-bar-chart][data-chart-orientation='horizontal']")

      expect(JSON.parse(pie["data-chart-values"])).to eq [30, 10]
      expect(JSON.parse(pie["data-chart-labels"]).first).to start_with "Rathaus"
      expect(JSON.parse(bar["data-chart-labels"]).last).to start_with "Online"
      expect(section).to have_text "Erhebungsorte"
    end

    it "stacks the hours with the series Mitmachbox and Online" do
      chart = page.find("[data-section='hours'] [data-bar-chart][data-chart-stacked='true']")
      series = JSON.parse(chart["data-chart-series"])

      expect(JSON.parse(chart["data-chart-labels"]).size).to eq 24
      expect(series.map { |entry| entry["label"] }).to eq %w[Mitmachbox Online]
      expect(series.first["values"][9]).to eq 30
      expect(series.last["values"][20]).to eq 10
    end

    it "caps the bar thickness of the day and hour charts so many bars shrink on a narrow screen" do
      expect(page.find("[data-section='timeline'] [data-bar-chart]")["data-chart-max-bar-thickness"]).to eq "24"
      expect(page.find("[data-section='hours'] [data-bar-chart]")["data-chart-max-bar-thickness"]).to eq "24"
      expect(page.find("[data-section='channels'] [data-bar-chart]")["data-chart-max-bar-thickness"]).to be_nil
    end

    it "wraps the section in a class that carries the accent colour for the footer styles" do
      wrapper = page.find(".phase-block.mitmachbox-evaluation")

      expect(wrapper["style"]).to include("--mitmachbox-accent:#0E7490")
    end

    it "lists the shares of the languages" do
      section = page.find("[data-section='languages']")

      expect(section).to have_text "Deutsch 75 %"
      expect(section).to have_text "Türkisch 25 %"
    end

    it "shows each question with its number, prompt, badges and figures" do
      section = page.find("[data-section='questions']")

      expect(section).to have_text "1. Wie gefällt Ihnen der Platz?"
      expect(section).to have_css(".kern-badge", text: "Pflicht")
      expect(section).to have_css(".kern-badge", text: "Einfachauswahl")
      expect(section).to have_text "75 %"
      expect(section).to have_css("#phase-#{phase_id}-mitmachbox-question-11-figures")
    end

    it "escapes the prompt of a question" do
      stats["results"]["questions"] = [question.merge("prompt" => "<script>alert(1)</script>Titel")]

      html = render_section.native.to_html

      expect(html).not_to include("<script>alert(1)</script>")
      expect(html).to include("&lt;script&gt;alert(1)&lt;/script&gt;Titel")
    end

    it "reads a question without figures tolerantly" do
      stats["results"]["questions"] = [{ "id" => 12, "prompt" => "Nur ein Titel", "question_type" => "unknown_type" }]

      page = render_section

      expect(page).to have_text "1. Nur ein Titel"
      expect(page).not_to have_css(".kern-badge", text: "Einfachauswahl")
    end
  end

  describe "the sections and their order" do
    it "wraps each visible block in a section with its key, in display order" do
      page = render_section

      keys = page.all("section[data-section]").map { |section| section["data-section"] }
      expect(keys).to eq %w[kpis timeline channels hours languages questions open_responses]
    end

    it "shows only the sections the selection includes" do
      selection = PdfServices::EvaluationPdfSelection.new(
        phase_ids: [phase_id], sections_by_phase: { phase_id => %w[kpis hours] }
      )

      keys = render_section(selection: selection).all("section[data-section]").map { |section| section["data-section"] }

      expect(keys).to eq %w[kpis hours]
    end

    it "hides the sections the footer hides" do
      keys = render_section(hidden_sections: ProjektPhase::FOOTER_HIDDEN_EVALUATION_SECTIONS)
        .all("section[data-section]").map { |section| section["data-section"] }

      expect(keys).not_to include("kpis")
      expect(keys).to include("timeline", "questions")
    end

    it "marks a block the public does not see when the visibility switches are shown" do
      visibility = ProjektPhaseEvaluationVisibility.new(show_timeline: true, show_channels: false)

      page = render_section(visibility_toggle: true, visibility: visibility,
                            visibility_toggle_url: "/toggle", tabbed: true)

      expect(page).to have_css("section[data-section='timeline']:not(.-hidden-from-public)")
      expect(page).to have_css("section[data-section='channels'].-hidden-from-public")
      expect(page).to have_css(".footer-evaluation-section-toggle[data-section-key='channels']")
      expect(page).to have_css("custom-tab-panel[for='stats'] > section[data-section='timeline']")
    end
  end

  describe "in the admin view" do
    let(:extra) { { admin_tools: true } }

    it "links the CSV export of the results" do
      page = render_section

      expect(page).to have_css("a[href='#{export_path}']", text: "Als CSV herunterladen")
    end
  end

  describe "in the public footer" do
    it "shows no export link" do
      page = render_section(hidden_sections: ProjektPhase::FOOTER_HIDDEN_EVALUATION_SECTIONS, only_tab: "stats")

      expect(page).not_to have_css("a[href='#{export_path}']")
      expect(page).not_to have_css("a[href*='mitmachbox_results']")
      expect(page).not_to have_text "Als CSV herunterladen"
    end

    it "shows no export link even in the KPI block" do
      expect(render_section).not_to have_css("a[href='#{export_path}']")
    end
  end

  describe "in the PDF" do
    let(:extra) { { pdf_mode: true, admin_tools: true } }

    it "has a PDF chunk for each visible section and no export link" do
      page = render_section

      chunks = page.all("[data-pdf-chunk]").map { |node| node["data-pdf-chunk"] }
      expect(chunks).to eq %w[kpis timeline channels hours languages questions open_responses].map { |key| "phase:#{phase_id}:#{key}" }
      expect(page).not_to have_css("a[href='#{export_path}']")
    end
  end

  describe "the empty states" do
    it "says an unlinked phase has no survey and draws no chart" do
      page = render_section(phase.merge("stats" => { "linked" => false, "responses_total" => 0 }))

      expect(page).to have_text "Diese Phase ist noch mit keiner Mitmachbox-Umfrage verbunden."
      expect(page).not_to have_css(".phase-key-metrics-card")
      expect(page).not_to have_css("canvas")
    end

    it "says a survey without a published version has no questions yet" do
      page = render_section(phase.merge("stats" => { "linked" => true, "published" => false, "responses_total" => 0 }))

      expect(page).to have_text "Noch keine veröffentlichte Version der Fragen."
      expect(page).not_to have_css("canvas")
    end

    it "marks the empty-state text with the phase-empty-note class" do
      page = render_section(phase.merge("stats" => { "linked" => false, "responses_total" => 0 }))

      expect(page).to have_css("p.phase-empty-note", text: "Diese Phase ist noch mit keiner Mitmachbox-Umfrage verbunden.")
    end

    it "shows zeros and no chart for a phase without responses" do
      empty = { "linked" => true, "published" => true, "responses_total" => 0, "responses_device" => 0,
                "responses_web" => 0, "places_count" => 0, "days_count" => 0, "languages_count" => 0,
                "open_text_count" => 0,
                "results" => results.merge("responses_total" => 0, "daily" => { "counts" => [0] * 14 }, "hourly" => [],
                                           "channels" => [], "languages" => [], "questions" => [question]),
                "report" => { "hourly" => { "channels" => [] } } }

      page = render_section(phase.merge("stats" => empty))

      expect(page).to have_css(".phase-key-metrics-card__value", text: "0", count: 6)
      expect(page).to have_text "Noch keine Antworten."
      expect(page).not_to have_css("canvas")
      expect(page.all("section[data-section]").map { |section| section["data-section"] }).to eq %w[kpis]
    end

    it "renders without any stored figures" do
      page = render_section(phase.merge("stats" => {}))

      expect(page).to have_text "Diese Phase ist noch mit keiner Mitmachbox-Umfrage verbunden."
    end
  end

  describe "free texts" do
    it "never shows a text the stored data should not contain" do
      stats["results"]["open_answers"] = { "texts" => [{ "text" => "GEHEIMER-FREITEXT" }] }
      stats["report"]["themes"] = [{ "quote" => "GEHEIMES-ZITAT" }]

      page = render_section(admin_tools: true)

      expect(page).not_to have_text "GEHEIMER-FREITEXT"
      expect(page).not_to have_text "GEHEIMES-ZITAT"
    end
  end

  describe "two Mitmachbox phases on one page" do
    it "does not repeat a DOM id" do
      other = phase.merge("phase_id" => 32, "phase_title" => "Bahnhof")

      render_section
      render_section(other)

      ids = Capybara.string(rendered).all("[id]").map { |node| node["id"] }
      expect(ids).not_to be_empty
      expect(ids.uniq.size).to eq ids.size
      expect(ids).to include("phase-31-mitmachbox-question-11-figures", "phase-32-mitmachbox-question-11-figures")
    end
  end
end

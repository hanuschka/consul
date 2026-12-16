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

  before { allow(Ai::Settings).to receive(:ai_available?).and_return(false) }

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
      expect(page.find(".phase-key-metrics-card", text: "Erhebungsort"))
        .to have_css(".phase-key-metrics-card__value", text: "1")
      expect(page).to have_css(".phase-key-metrics-card__label", exact_text: "Erhebungsort")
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

    it "colours the online bar of the places like the online series of the hours, the boxes in the accent" do
      bar = page.find("[data-section='channels'] [data-bar-chart][data-chart-orientation='horizontal']")
      hours = JSON.parse(page.find("[data-section='hours'] [data-bar-chart]")["data-chart-series"])

      expect(JSON.parse(bar["data-chart-colors"])).to eq [accent, hours.last["color"]]
      expect(hours.last["color"]).to eq "#67E8F9"
    end

    it "takes the online colour of the hours for the places on the admin page too" do
      page = render_section(plain: true)
      bar = page.find("[data-section='channels'] [data-bar-chart][data-chart-orientation='horizontal']")
      hours = JSON.parse(page.find("[data-section='hours'] [data-bar-chart]")["data-chart-series"])

      expect(JSON.parse(bar["data-chart-colors"])).to eq hours.map { |series| series["color"] }
      expect(hours.first["color"]).not_to eq hours.last["color"]
    end

    it "draws a single place as bars only, without a pie that would be full" do
      online_only = results.merge("channels" => [{ "source" => "web", "location" => nil, "count" => 10 }])
      section = render_section(phase.merge("stats" => stats.merge("results" => online_only)))
        .find("[data-section='channels']")

      expect(section).not_to have_css("[data-pie-chart]")
      expect(section).to have_css("[data-bar-chart][data-chart-orientation='horizontal']")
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

    it "names the visibility switches like the blocks" do
      page = render_section(visibility_toggle: true, visibility: ProjektPhaseEvaluationVisibility.new,
                            visibility_toggle_url: "/toggle")
      label = lambda do |key|
        page.find(".footer-evaluation-section-toggle[data-section-key='#{key}'] custom-switch")["aria-label"]
      end

      expect(label.call("open_responses")).to eq "Öffentlich: Freitexte"
      expect(label.call("timeline")).to eq "Öffentlich: Verlauf der Antworten"
      expect(label.call("questions")).to eq "Öffentlich: Fragen"
      expect(label.call("kpis")).to eq "Öffentlich: Kennzahlen"
    end
  end

  describe "in the admin view" do
    let(:extra) { { admin_tools: true } }

    it "links the CSV export of the results" do
      page = render_section

      expect(page).to have_css("a[href='#{export_path}']", text: "Alle Antworten als CSV")
    end
  end

  describe "in the public footer" do
    it "shows no export link" do
      page = render_section(hidden_sections: ProjektPhase::FOOTER_HIDDEN_EVALUATION_SECTIONS, only_tab: "stats")

      expect(page).not_to have_css("a[href='#{export_path}']")
      expect(page).not_to have_css("a[href*='mitmachbox_results']")
      expect(page).not_to have_text "Alle Antworten als CSV"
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

  describe "the round comparison" do
    let(:comparison) do
      { "rounds" => [
          { "survey_id" => 7, "round_number" => 1, "title" => "Marktplatz", "period" => ["2026-10-01", "2026-10-14"],
            "days" => 14, "running" => false, "responses_total" => 30 },
          { "survey_id" => 9, "round_number" => 2, "title" => "Marktplatz – Runde 2", "period" => ["2026-11-01", nil],
            "days" => nil, "running" => true, "responses_total" => 40 }
        ],
        "questions" => [
          { "lineage_key" => "q1", "prompt" => "Wie gefällt Ihnen der Platz?", "question_type" => "single_choice",
            "rounds" => [
              { "survey_id" => 7, "answered" => 30, "small" => false, "mean" => nil,
                "options" => [{ "lineage_key" => "o1", "label" => "Gut", "count" => 15, "percent" => 50, "delta_pp" => nil },
                              { "lineage_key" => "o2", "label" => "Schlecht", "count" => 15, "percent" => 50, "delta_pp" => nil }] },
              { "survey_id" => 9, "answered" => 8, "small" => true, "mean" => nil,
                "options" => [{ "lineage_key" => "o1", "label" => "Gut", "count" => 5, "percent" => 63, "delta_pp" => 13 },
                              { "lineage_key" => "o2", "label" => "Schlecht", "count" => 3, "percent" => 37, "delta_pp" => -13 }] }
            ] },
          { "lineage_key" => "q2", "prompt" => "Wie wichtig?", "question_type" => "rating",
            "rounds" => [
              { "survey_id" => 7, "answered" => 30, "small" => false, "mean" => 3.0,
                "options" => [{ "lineage_key" => "r1", "label" => "1", "count" => 3, "percent" => 10, "delta_pp" => nil }] },
              { "survey_id" => 9, "answered" => 40, "small" => false, "mean" => 3.4,
                "options" => [{ "lineage_key" => "r1", "label" => "1", "count" => 4, "percent" => 10, "delta_pp" => 0 }] }
            ] },
          { "lineage_key" => "q3", "prompt" => "Was nutzen Sie?", "question_type" => "multiple_choice",
            "rounds" => [
              { "survey_id" => 7, "answered" => 25, "small" => false, "mean" => nil,
                "options" => [{ "lineage_key" => "m1", "label" => "Bank", "count" => 20, "percent" => 80, "delta_pp" => nil }] },
              { "survey_id" => 9, "answered" => 40, "small" => false, "mean" => nil,
                "options" => [{ "lineage_key" => "m1", "label" => "Bank", "count" => 20, "percent" => 50, "delta_pp" => -30 }] }
            ] }
        ],
        "not_compared" => 2,
        "hints" => [{ "kind" => "places", "text" => "Erhebungsorte Runde 1: Rathaus" }],
        "representative_note" => "Die Befragungen sind nicht repräsentativ." }
    end
    let(:rounds_stats) { stats.merge("report" => report.merge("comparison" => comparison)) }
    let(:rounds_phase) { phase.merge("stats" => rounds_stats) }
    let(:page) { render_section(rounds_phase) }
    let(:block) { page.find("section[data-section='rounds']") }

    it "sits after the questions and before the cross tabs and free texts" do
      table = { "question" => "q1", "by" => "channel", "question_prompt" => "Frage", "options" => [], "rows" => [] }
      with_tables = rounds_stats.merge("report" => rounds_stats["report"].merge("crosstabs" => [table]))

      keys = render_section(phase.merge("stats" => with_tables)).all("section[data-section]").map { |section| section["data-section"] }

      expect(keys).to eq %w[kpis timeline channels hours languages questions rounds crosstabs open_responses]
    end

    it "has the title and the lead" do
      expect(block).to have_text "Vergleich mit früheren Runden"
      expect(block).to have_text "Verglichen werden die Fragen, die in jeder Runde wörtlich gleich gestellt wurden."
      expect(block).to have_text "Prozentpunkten (Pp) gegenüber der letzten Runde mit dieser Frage."
    end

    it "has one legend line per round with the period and the running mark" do
      legend = block.all(".mitmachbox-rounds__legend li").map { |entry| entry.text.squish }

      expect(legend).to eq ["Runde 1 · 01.10.2026 – 14.10.2026 · 30 Antworten",
                            "Runde 2 · 01.11.2026 · 40 Antworten · läuft noch"]
    end

    it "shows each question with its prompt" do
      expect(block.all(".mitmachbox-rounds__question h4").map { |title| title.text.squish })
        .to eq ["Wie gefällt Ihnen der Platz?", "Wie wichtig?", "Was nutzen Sie?"]
    end

    it "draws one bar per round and option, the current round strong and the earlier lighter" do
      option = block.first(".mitmachbox-rounds__question").find(".mitmachbox-rounds__option", text: "Gut")
      fills = option.all(".mitmachbox-rounds__fill")

      expect(fills.size).to eq 2
      expect(fills.map { |fill| fill["style"] }).to eq ["width:50%", "width:63%"]
      expect(fills.first[:class].split).to include("-earlier")
      expect(fills.last[:class].split).to include("-current")
      expect(fills.map { |fill| fill[:class].split }.flatten).not_to include("-small")
    end

    it "shows the percent and the delta, plus, minus and plus-minus zero" do
      first_question, rating = block.all(".mitmachbox-rounds__question").first(2)

      expect(first_question.find(".mitmachbox-rounds__option", text: "Gut")).to have_text "63 % +13 Pp"
      expect(first_question.find(".mitmachbox-rounds__option", text: "Schlecht")).to have_text "37 % −13 Pp"
      expect(rating).to have_text "10 % ±0 Pp"
      expect(first_question.find(".mitmachbox-rounds__option", text: "Gut").all(".mitmachbox-rounds__delta").size).to eq 1
    end

    it "shows the mean of a rating question, the base of each round and the tendency" do
      meta = block.all(".mitmachbox-rounds__question")[1].find(".mitmachbox-rounds__meta").text.squish

      expect(meta).to include "Runde 1: n = 30 · Ø 3,0"
      expect(meta).to include "Runde 2: n = 40 · Ø 3,4"
      expect(block.first(".mitmachbox-rounds__question").find(".mitmachbox-rounds__meta"))
        .to have_text "Runde 2: n = 8 · nur Tendenz"
    end

    it "notes a multiple choice question" do
      expect(block.all(".mitmachbox-rounds__question")[2]).to have_text "Mehrfachauswahl, Prozente je Teilnehmende"
      expect(block.first(".mitmachbox-rounds__question")).not_to have_text "Mehrfachauswahl"
    end

    it "shows the foot for a small group and the not compared line" do
      expect(block).to have_text "Nur Tendenz: In dieser Runde haben weniger als 10 Personen " \
                                 "die Frage beantwortet."
      expect(block).not_to have_text "blasse"
      expect(block).to have_text "Nicht verglichen: 2 Fragen, die es nur in dieser Runde gibt"
    end

    it "shows no foot when no round is small and no not compared line when all are compared" do
      comparison["questions"][0]["rounds"][1]["small"] = false
      comparison["not_compared"] = 0

      expect(block).not_to have_text "Nur Tendenz: In dieser Runde"
      expect(block).not_to have_text "Nicht verglichen"
    end

    it "shows the hints and the representative note" do
      expect(block).to have_text "Erhebungsorte Runde 1: Rathaus"
      expect(block).to have_text "Die Befragungen sind nicht repräsentativ."
    end

    it "escapes everything the platform sent" do
      comparison["hints"] = [{ "kind" => "places", "text" => "<script>alert(1)</script>Hinweis" }]
      comparison["representative_note"] = "<img src=x onerror=alert(2)>"
      comparison["questions"][0]["prompt"] = "<script>alert(3)</script>Frage"
      comparison["questions"][0]["rounds"][0]["options"][0]["label"] = "<b>Gut</b>"
      comparison["questions"][0]["rounds"][1]["options"][0]["label"] = "<b>Gut</b>"

      html = page.native.to_html

      expect(html).not_to include("<script>alert")
      expect(html).not_to include("<img src=x")
      expect(html).not_to include("<b>Gut</b>")
      expect(html).to include("&lt;script&gt;alert(1)&lt;/script&gt;Hinweis")
      expect(html).to include("&lt;script&gt;alert(3)&lt;/script&gt;Frage")
    end

    it "is hidden for round 1 (comparison null), without a comparison and for a single round" do
      [nil, { "rounds" => [comparison["rounds"].first] }].each do |value|
        stats = rounds_stats.merge("report" => report.merge("comparison" => value))

        expect(render_section(phase.merge("stats" => stats))).not_to have_css("section[data-section='rounds']")
      end

      expect(render_section).not_to have_css("section[data-section='rounds']")
    end

    it "is hidden in the footer when the visibility switch is off and shown when it is on" do
      only_hidden = ProjektPhase::FOOTER_HIDDEN_EVALUATION_SECTIONS + %w[rounds]

      expect(render_section(rounds_phase, hidden_sections: only_hidden, only_tab: "stats"))
        .not_to have_css("section[data-section='rounds']")
      expect(render_section(rounds_phase, hidden_sections: ProjektPhase::FOOTER_HIDDEN_EVALUATION_SECTIONS, only_tab: "stats"))
        .to have_css("section[data-section='rounds']")
    end

    it "belongs to the stats tab" do
      page = render_section(rounds_phase, tabbed: true)

      expect(page).to have_css("custom-tab-panel[for='stats'] > section[data-section='rounds']")
    end

    it "is part of the PDF when the selection includes it" do
      selection = PdfServices::EvaluationPdfSelection.new(
        phase_ids: [phase_id], sections_by_phase: { phase_id => %w[kpis rounds] }
      )

      chunks = render_section(rounds_phase, pdf_mode: true, selection: selection).all("[data-pdf-chunk]").map { |node| node["data-pdf-chunk"] }

      expect(chunks).to eq %W[phase:#{phase_id}:kpis phase:#{phase_id}:rounds]
    end

    it "is left out of the PDF when the selection does not include it" do
      selection = PdfServices::EvaluationPdfSelection.new(
        phase_ids: [phase_id], sections_by_phase: { phase_id => %w[kpis questions] }
      )

      page = render_section(rounds_phase, pdf_mode: true, selection: selection)

      expect(page).not_to have_css("section[data-section=rounds]")
    end

    it "carries the switch in the admin visibility view and is off by default" do
      visibility = ProjektPhaseEvaluationVisibility.new

      page = render_section(rounds_phase, visibility_toggle: true, visibility: visibility, visibility_toggle_url: "/toggle")

      expect(page).to have_css("section[data-section='rounds'].-hidden-from-public")
      expect(page).to have_css(".footer-evaluation-section-toggle[data-section-key='rounds']")
    end

    it "uses no script, chart or canvas" do
      expect(block).not_to have_css("canvas, script, [data-bar-chart], [data-pie-chart]")
    end
  end

  describe "the AI blocks" do
    let(:finding) do
      { "label" => "Zustimmung", "title" => "Hohe Zustimmung zum Platz", "body" => "30 von 40 finden den Platz gut.",
        "sentiment" => "positive", "references" => [] }
    end
    let(:with_findings) { phase.merge("key_findings" => [finding]) }

    # Each render adds to the same output, so the negative cases come first.
    it "renders the findings block only with AI and findings" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(false)
      expect(render_section(with_findings)).not_to have_css("section[data-section='key_findings']")

      allow(Ai::Settings).to receive(:ai_available?).and_return(true)
      expect(render_section(phase.merge("key_findings" => []))).not_to have_css("section[data-section='key_findings']")

      page = render_section(with_findings, tabbed: true)

      expect(page).to have_css(
        "custom-tab-panel[for='ai'] > section[data-section='key_findings'][data-pdf-chunk='phase:#{phase_id}:key_findings']"
      )
      expect(page).to have_css("section[data-section='key_findings'] .insight-title", text: "Hohe Zustimmung zum Platz")
      expect(page).not_to have_css("section[data-section='key_findings'] .insight-disclosure")
    end

    it "renders the question form with AI and not without" do
      record = create(:mitmachbox_phase)
      data = phase.merge("phase_id" => record.id)
      allow(view).to receive(:can?).and_return(true)

      allow(Ai::Settings).to receive(:ai_available?).and_return(false)
      expect(render_section(data)).not_to have_css("section[data-section='ai_questions']")

      allow(Ai::Settings).to receive(:ai_available?).and_return(true)
      page = render_section(data, tabbed: true)

      expect(page).to have_css("custom-tab-panel[for='ai'] > section[data-section='ai_questions'] form textarea[name='question']")
    end

    it "keeps both AI blocks out of the footer's stats tab, also with AI" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)

      page = render_section(with_findings, only_tab: "stats", hidden_sections: ProjektPhase::FOOTER_HIDDEN_EVALUATION_SECTIONS)

      expect(page).not_to have_css("section[data-section='key_findings'], section[data-section='ai_questions']")
      expect(page).not_to have_text "Hohe Zustimmung zum Platz"
    end

    it "puts the findings into the PDF only when the selection includes them" do
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)
      selection = PdfServices::EvaluationPdfSelection.new(
        phase_ids: [phase_id], sections_by_phase: { phase_id => %w[kpis key_findings] }
      )

      chunks = render_section(with_findings, pdf_mode: true, selection: selection).all("[data-pdf-chunk]").map { |node| node["data-pdf-chunk"] }

      expect(chunks).to eq %W[phase:#{phase_id}:kpis phase:#{phase_id}:key_findings]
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

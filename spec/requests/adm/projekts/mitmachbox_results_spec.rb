require "rails_helper"

# The results tab of a Mitmachbox phase: the live figures of the phase's survey
# from the platform, narrowed by channel, language and basis, with a summary,
# the timeline and one card per question.
describe "Adm Mitmachbox results tab", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:survey_id) { projekt_phase.mitmachbox_survey_id }
  let(:tab_path) { mitmachbox_results_adm_projekts_phase_path(projekt_phase) }
  # What the minute refresh requests: the marker makes the tab answer with the turbo stream.
  let(:refresh_path) { "#{tab_path}?refresh=1" }

  let(:web_channel) { { "source" => "web", "location" => nil, "devices" => [], "count" => 10 } }
  let(:box_channel) { { "source" => "device", "location" => "Rathaus", "devices" => ["MMB-V2-0007"], "count" => 30 } }
  let(:channels) { [web_channel] }
  let(:languages) { [{ "language" => "de", "count" => 40 }] }
  let(:version_languages) { [] }
  let(:confirmation_counts) { { "all" => 40, "confirmed" => 0 } }
  let(:basis) { "all" }
  let(:responses_total) { 40 }
  let(:by_source) { { "device" => 30, "web" => 10 } }

  let(:single_question) do
    { "id" => 11, "position" => 1, "prompt" => "Wie gefällt Ihnen der Platz?", "question_type" => "single_choice",
      "required" => true, "answered" => 40, "reached" => 40, "open_answer_count" => 0,
      "options" => [
        { "id" => 111, "position" => 1, "label" => "Gut", "open_answer" => false, "count" => 30,
          "count_by_source" => { "device" => 20, "web" => 10 } },
        { "id" => 112, "position" => 2, "label" => "Schlecht", "open_answer" => false, "count" => 10,
          "count_by_source" => { "device" => 10, "web" => 0 } }
      ] }
  end
  let(:rating_question) do
    { "id" => 12, "position" => 2, "prompt" => "Wie sicher fühlen Sie sich?", "question_type" => "rating",
      "required" => false, "answered" => 4, "reached" => 36, "open_answer_count" => 0,
      "options" => (1..5).map do |position|
        { "id" => 120 + position, "position" => position, "label" => position.to_s, "open_answer" => false,
          "count" => { 4 => 3, 5 => 1 }.fetch(position, 0), "count_by_source" => { "device" => 0, "web" => 0 } }
      end }
  end
  let(:multiple_question) do
    { "id" => 13, "position" => 3, "prompt" => "Was fehlt?", "question_type" => "multiple_choice",
      "required" => false, "answered" => 20, "reached" => 40, "open_answer_count" => 0,
      "options" => [{ "id" => 131, "position" => 1, "label" => "Bänke", "open_answer" => false, "count" => 15,
                      "count_by_source" => { "device" => 15, "web" => 0 } }] }
  end
  let(:questions) { [single_question, rating_question, multiple_question] }
  let(:hourly) do
    [{ "hour" => "2026-11-26T09:00", "count" => 3 }, { "hour" => "2026-11-26T10:00", "count" => 2 },
     { "hour" => "2026-11-27T14:00", "count" => 35 }]
  end
  let(:daily) { { "from" => "2026-11-14", "to" => "2026-11-27", "counts" => [0] * 11 + [3, 2, 35] } }

  let(:results) do
    { "version" => { "id" => 5, "version_number" => 2, "published_at" => "2026-11-20T08:00:00Z",
                     "languages" => version_languages },
      "basis" => basis, "confirmation_counts" => confirmation_counts,
      "responses_total" => responses_total, "responses_total_by_source" => by_source,
      "first_captured_at" => "2026-11-14T09:30:00Z", "last_captured_at" => "2026-11-27T13:10:00Z",
      "daily" => daily, "hourly" => hourly, "channels" => channels, "languages" => languages,
      "questions" => questions, "live_now" => false, "live_from" => nil }
  end

  let(:results_resource) { instance_double(Mitmachbox::Resources::Results, find: results, export_csv: "a;b\n1;2\n") }
  let(:suspicious) { { "min_group" => 3, "series_gap_seconds" => 30, "extra_count" => 0, "groups" => [] } }
  let(:suspicious_resource) { instance_double(Mitmachbox::Resources::SuspiciousResponses, find: suspicious) }
  let(:client) { instance_double(Mitmachbox::Client, results: results_resource, suspicious_responses: suspicious_resource) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def tab(query = nil)
    get(query ? "#{tab_path}?#{query}" : tab_path)
    Capybara.string(response.body)
  end

  def t_res(key, **options)
    I18n.t("adm.projekts.phases.mitmachbox_results.#{key}", locale: :de, **options)
  end

  def t_err(key)
    I18n.t("adm.projekts.mitmachbox.errors.#{key}", locale: :de)
  end

  def query_of(href)
    Rack::Utils.parse_query(URI.parse(href).query)
  end

  describe "unfiltered" do
    it "explains the tab in a hint" do
      expect(tab).to have_css(".adm-hint__text", text: t_res(:hint_text))
    end

    it "asks the platform without any filter key" do
      tab

      expect(results_resource).to have_received(:find).with(survey_id)
    end

    it "shows the total, the split by channel, the period and the latency hint" do
      page = tab

      expect(page).to have_css("#mitmachbox-results-summary")
      expect(page).to have_text "40 Antworten"
      expect(page).to have_text "30 über Boxen · 10 online"
      expect(page).to have_text "Zeitraum"
      expect(page).to have_text "14.11.2026 – 27.11.2026"
      expect(page).to have_text t_res("latency_hint")
      expect(page).to have_css("a[href='#{mitmachbox_results_export_adm_projekts_phase_path(projekt_phase)}']", text: t_res("export_button"))
    end

    it "says all online or all over the boxes when only one channel answered" do
      allow(results_resource).to receive(:find).and_return(results.merge("responses_total_by_source" => { "device" => 0, "web" => 40 }))
      expect(tab).to have_text "alle online"

      allow(results_resource).to receive(:find).and_return(results.merge("responses_total_by_source" => { "device" => 40, "web" => 0 }))
      expect(tab).to have_text "alle über Boxen"
    end

    it "draws the 14 days of the timeline as a bar chart on its card" do
      page = tab

      card = page.find("#mitmachbox-results-timeline[data-controller='adm-charts']")
      chart = card.find("[data-bar-chart]")
      expect(JSON.parse(chart["data-chart-labels"]).size).to eq 14
      expect(JSON.parse(chart["data-chart-values"])).to eq([0] * 11 + [3, 2, 35])
      expect(card).to have_text t_res("timeline.card_title")
      expect(card).to have_text "14.11. – 27.11.2026 · pro Tag"
      expect(card).to have_text "Ø 2,9 pro Tag"
      expect(card).to have_link(t_res("timeline.chip_hourly"))
      expect(card).to have_link(t_res("timeline.chip_daily"))
    end

    it "shows every question with percent, count, type label and footer in its figures block" do
      page = tab

      figures = page.find("#mitmachbox-question-11-figures")
      expect(figures).to have_text "75 %"
      expect(figures).to have_text "25 %"
      expect(figures).to have_text "Gut"
      expect(figures).to have_text "40 von 40 haben geantwortet."
      expect(page).to have_text "Wie gefällt Ihnen der Platz?"
      expect(page).to have_text "Einfachauswahl"
      expect(page).to have_text t_res("question.required")

      expect(page.find("#mitmachbox-question-13-figures"))
        .to have_text "Mehrfachauswahl: 20 von 40 haben geantwortet, Prozente je Teilnehmende."
      expect(page.find("#mitmachbox-question-12-figures").text.squish)
        .to include "4 von 36 haben geantwortet. 4 Durchläufe haben diese Frage übersprungen."
      expect(page).to have_text "Bewertung"
    end

    it "says one run skipped a question in the singular" do
      rating = rating_question.merge("reached" => 39)
      allow(results_resource).to receive(:find).and_return(results.merge("questions" => [rating]))

      expect(tab.find("#mitmachbox-question-12-figures")).to have_text "Ein Durchlauf hat diese Frage übersprungen."
    end

    it "shows the average of a rating question with a comma" do
      figures = tab.find("#mitmachbox-question-12-figures")

      expect(figures).to have_text "4,3"
      expect(figures).to have_text "Durchschnitt von 5"
    end

    it "renders empty wrappers for the live badge and the duplicates block, and no free-text frame yet" do
      page = tab

      expect(page.find("#mitmachbox-results-live", visible: :all).text).to be_blank
      expect(page.find("#mitmachbox-results-suspicious", visible: :all).text).to be_blank
      expect(page).not_to have_css("[id^='mitmachbox-open-answers-']")
    end

    it "has no placeholder for the empty state when there are answers" do
      expect(tab).not_to have_css("#mitmachbox-results-empty")
    end

    it "shows answers, period and languages as tiles of the evaluation page, each once, all inside the summary" do
      allow(results_resource).to receive(:find).and_return(results.merge("languages" => [{ "language" => "de", "count" => 30 }, { "language" => "tr", "count" => 10 }]))

      summary = tab.find("#mitmachbox-results-summary")

      labels = summary.all(".phase-key-metrics-grid .phase-key-metrics-card__label").map(&:text)
      expect(labels.size).to eq 3
      expect(labels.last(2)).to eq ["Zeitraum", "Sprachen"]
      expect(summary.all(".phase-key-metrics-card__icon").map { |icon| icon[:style] }.uniq).to eq ["color: #0E7490; background: #CFFAFE;"]
      expect(summary).to have_text("Zeitraum", count: 1)
      expect(summary).not_to have_text("veröffentlicht am")
    end

    it "names in the overview hint when the current questions were published" do
      expect(tab).to have_css("p.kern-body--muted", text: "Alle Antworten auf die aktuellen Fragen (veröffentlicht am 20. November")
    end

    it "titles the language tile plainly without a filter" do
      allow(results_resource).to receive(:find).and_return(results.merge("languages" => [{ "language" => "de", "count" => 30 }, { "language" => "tr", "count" => 10 }]))

      tile = tab.find("#mitmachbox-results-summary")

      expect(tile).to have_text "Sprachen"
      expect(tile).not_to have_text "Sprachen · alle Antworten"
    end
  end

  describe "the way to the cross tabs" do
    it "points from the questions to the cross tabs of the phase in the evaluation" do
      section = tab.find("#mitmachbox-results-questions")
      href = evaluation_phase_adm_projekts_projekt_path(projekt_phase.projekt, projekt_phase.id,
                                                        anchor: "mitmachbox-crosstabs-#{projekt_phase.id}")

      expect(section).to have_link "Kreuztabellen in der Auswertung", href: href
    end
  end

  describe "few answers" do
    let(:responses_total) { 29 }

    it "warns below 30 answers and names the weight of one answer" do
      expect(tab).to have_text "Erst 29 Antworten: Bei so wenigen Antworten schwanken die Prozentwerte noch stark. " \
                               "Eine einzelne Antwort macht hier 3 Prozentpunkte aus."
    end

    context "with one answer" do
      let(:responses_total) { 1 }

      it "uses the singular and 100 points" do
        page = tab

        expect(page).to have_text "Erst 1 Antwort: Bei so wenigen Antworten schwanken die Prozentwerte noch stark. " \
                                  "Eine einzelne Antwort macht hier 100 Prozentpunkte aus."
        expect(page.find("#mitmachbox-results-summary")).to have_text "1 Antwort"
      end
    end

    context "with 30 answers" do
      let(:responses_total) { 30 }

      it "shows no hint" do
        expect(tab).not_to have_text "Bei so wenigen Antworten"
      end
    end
  end

  describe "filters" do
    let(:channels) { [web_channel, box_channel] }
    let(:languages) { [{ "language" => "de", "count" => 30 }, { "language" => "tr", "count" => 10 }] }
    let(:confirmation_counts) { { "all" => 40, "confirmed" => 12 } }

    it "passes channel, language and basis to the platform and preselects the selects" do
      page = tab("channel=loc:Rathaus&language=de&basis=confirmed")

      expect(results_resource).to have_received(:find)
        .with(survey_id, source: "device", location: "Rathaus", language: "de", basis: "confirmed")
      expect(page).to have_select(t_res("filters.channel_label"), selected: "Rathaus (MMB-V2-0007) · 30 Antworten")
      expect(page).to have_select(t_res("filters.language_label"), selected: "Deutsch · 30 Antworten")
      expect(page).to have_select(t_res("filters.basis_label"), selected: "Nur bestätigte (12)")
    end

    it "labels the options with the copy of the platform" do
      page = tab

      expect(page).to have_select(t_res("filters.channel_label"),
                                  options: ["Allen Standorten und online", "Online · 10 Antworten",
                                            "Rathaus (MMB-V2-0007) · 30 Antworten"])
      expect(page).to have_select(t_res("filters.language_label"),
                                  options: ["Alle Sprachen", "Deutsch · 30 Antworten", "Türkisch · 10 Antworten"])
      expect(page).to have_select(t_res("filters.basis_label"),
                                  options: ["Wie im Überblick eingestellt (alle Stimmen)", "Alle Stimmen (40)",
                                            "Nur bestätigte (12)"])
    end

    it "offers the project's own rule, all votes and confirmed votes, and selects the project's rule without a filter" do
      select = tab.find("select#mitmachbox-results-basis")

      expect(select.all("option").map { |option| [option[:value], option.text] })
        .to eq [["", "Wie im Überblick eingestellt (alle Stimmen)"], ["all", "Alle Stimmen (40)"],
                ["confirmed", "Nur bestätigte (12)"]]
      expect(select.find("option[selected]").value).to eq ""
    end

    it "does not derive the selection from the basis the platform reports" do
      allow(results_resource).to receive(:find).and_return(results.merge("basis" => "confirmed"))

      expect(tab.find("select#mitmachbox-results-basis").find("option[selected]").value).to eq ""
    end

    it "selects the filtered basis, also when the platform echoes it" do
      allow(results_resource).to receive(:find).and_return(results.merge("basis" => "confirmed"))
      expect(tab("basis=confirmed").find("select#mitmachbox-results-basis").find("option[selected]").value).to eq "confirmed"

      allow(results_resource).to receive(:find).and_return(results.merge("basis" => "all"))
      page = tab("basis=all")
      expect(page.find("select#mitmachbox-results-basis").find("option[selected]").value).to eq "all"
      expect(page).to have_link(t_res("filters.reset"))
    end

    it "keeps basis=all when the form is submitted again with its own values" do
      selected = tab("basis=all").find("select#mitmachbox-results-basis").find("option[selected]").value

      tab("basis=#{selected}&language=de")

      expect(results_resource).to have_received(:find).with(survey_id, language: "de", basis: "all")
    end

    it "treats the blank basis a form without a filter submits as no filter" do
      page = tab("basis=&language=de")

      expect(results_resource).to have_received(:find).with(survey_id, language: "de")
      expect(page.find("select#mitmachbox-results-basis").find("option[selected]").value).to eq ""
    end

    it "does not count the untouched form as a filter" do
      page = tab

      expect(page).not_to have_link(t_res("filters.reset"))
      expect(results_resource).to have_received(:find).with(survey_id)
    end

    it "gives a bookmarked place the platform no longer lists its own channel option" do
      page = tab("channel=loc:Alter%20Markt")

      select = page.find("select#mitmachbox-results-channel")
      expect(select.find("option[selected]").value).to eq "loc:Alter Markt"
      expect(select.find("option[selected]").text).to eq "Alter Markt"
    end

    it "escapes the place name of such a channel option" do
      get "#{tab_path}?channel=loc:%3Cb%3EFoyer%3C%2Fb%3E"

      expect(response.body).to include("&lt;b&gt;Foyer&lt;/b&gt;")
      expect(response.body).not_to include("<b>Foyer</b>")
    end

    it "titles the language tile as counting all answers while a filter is set" do
      tile = tab("channel=web").find("#mitmachbox-results-summary")

      expect(tile).to have_text "Sprachen · alle Antworten"
    end

    it "does the same for a language or basis filter" do
      expect(tab("language=de").find("#mitmachbox-results-summary")).to have_text "Sprachen · alle Antworten"
      expect(tab("basis=all").find("#mitmachbox-results-summary")).to have_text "Sprachen · alle Antworten"
    end

    it "submits on change and keeps a button for use without JavaScript" do
      page = tab

      form = page.find("form[data-controller='shared--auto-submit-form']")
      expect(form[:method]).to eq "get"
      expect(form[:action]).to eq tab_path
      expect(form["data-action"]).to include "change->shared--auto-submit-form#submit"
      expect(form).to have_css("noscript button[type=submit]", text: t_res("filters.submit"), visible: :all)
    end

    it "offers the reset link only while a filter is set" do
      expect(tab).not_to have_link(t_res("filters.reset"))
      expect(tab("language=de")).to have_link(t_res("filters.reset"), href: tab_path)
    end

    it "shows the channel select only with more than one channel" do
      allow(results_resource).to receive(:find).and_return(results.merge("channels" => [web_channel]))

      expect(tab).not_to have_select(t_res("filters.channel_label"))
    end

    it "shows the language select for a version with languages, with several answered languages or with a language filter" do
      one_language = results.merge("languages" => [{ "language" => "de", "count" => 40 }])
      allow(results_resource).to receive(:find).and_return(one_language)
      expect(tab).not_to have_select(t_res("filters.language_label"))

      expect(tab("language=de")).to have_select(t_res("filters.language_label"), selected: "Deutsch · 40 Antworten")

      with_version_languages = one_language.deep_merge("version" => { "languages" => ["tr"] })
      allow(results_resource).to receive(:find).and_return(with_version_languages)
      expect(tab).to have_select(t_res("filters.language_label"))

      allow(results_resource).to receive(:find).and_return(results)
      expect(tab).to have_select(t_res("filters.language_label"))
    end

    it "keeps a filtered language the platform did not count as an option without answers" do
      allow(results_resource).to receive(:find).and_return(results.merge("languages" => [{ "language" => "de", "count" => 40 }]))

      expect(tab("language=fr")).to have_select(t_res("filters.language_label"), selected: "Französisch · 0 Antworten")
    end

    it "shows the basis select once something is confirmed, when only confirmed ones count or with a basis filter" do
      unconfirmed = results.merge("confirmation_counts" => { "all" => 40, "confirmed" => 0 })
      allow(results_resource).to receive(:find).and_return(unconfirmed)
      expect(tab).not_to have_select(t_res("filters.basis_label"))

      expect(tab("basis=all")).to have_select(t_res("filters.basis_label"), selected: "Alle Stimmen (40)")

      allow(results_resource).to receive(:find).and_return(unconfirmed.merge("basis" => "confirmed"))
      expect(tab).to have_select(t_res("filters.basis_label"),
                                 selected: "Wie im Überblick eingestellt (nur bestätigte)")

      allow(results_resource).to receive(:find).and_return(results)
      expect(tab).to have_select(t_res("filters.basis_label"))
    end

    it "shows no basis select while every vote is confirmed" do
      allow(results_resource).to receive(:find)
        .and_return(results.merge("confirmation_counts" => { "all" => 40, "confirmed" => 40 }))

      expect(tab).not_to have_select(t_res("filters.basis_label"))
    end

    it "shows no filter bar when no select applies" do
      bare = results.merge("channels" => [web_channel], "languages" => [],
                           "confirmation_counts" => { "all" => 40, "confirmed" => 0 })
      allow(results_resource).to receive(:find).and_return(bare)

      expect(tab).not_to have_css("form[data-controller='shared--auto-submit-form']")
    end

    it "counts boxes of one place and names boxes without a place" do
      many = { "source" => "device", "location" => "Marktplatz", "devices" => %w[MMB-1 MMB-2], "count" => 1 }
      none = { "source" => "device", "location" => nil, "devices" => ["MMB-3"], "count" => 2 }
      allow(results_resource).to receive(:find).and_return(results.merge("channels" => [web_channel, many, none]))

      expect(tab).to have_select(t_res("filters.channel_label"),
                                 options: ["Allen Standorten und online", "Online · 10 Antworten",
                                           "Marktplatz (2 Boxen) · 1 Antwort", "Ohne Standort (MMB-3) · 2 Antworten"])
    end

    it "selects boxes without a place by the value loc:" do
      none = { "source" => "device", "location" => nil, "devices" => ["MMB-3"], "count" => 2 }
      allow(results_resource).to receive(:find).and_return(results.merge("channels" => [web_channel, none]))

      page = tab("channel=loc:")

      expect(results_resource).to have_received(:find).with(survey_id, source: "device", location: "")
      expect(page).to have_select(t_res("filters.channel_label"), selected: "Ohne Standort (MMB-3) · 2 Antworten")
    end

    it "escapes a place name that contains markup" do
      foyer = { "source" => "device", "location" => "Bürgerhaus <b>Foyer</b>", "devices" => ["MMB-1"], "count" => 3 }
      allow(results_resource).to receive(:find).and_return(results.merge("channels" => [web_channel, foyer]))

      get tab_path

      expect(response.body).to include("Bürgerhaus &lt;b&gt;Foyer&lt;/b&gt; (MMB-1) · 3 Antworten")
      expect(response.body).not_to include("<b>Foyer</b>")
    end

    it "ignores a hand-made filter value instead of sending it to the platform" do
      tab("channel=banana&basis=maybe&language=de%20x")

      expect(results_resource).to have_received(:find).with(survey_id)
    end
  end

  describe "hourly view" do
    it "shows the 24 hours of the day with its title and links to the next day that keep the filter" do
      page = tab("view=hourly&day=2026-11-26&language=de")

      card = page.find("#mitmachbox-results-timeline")
      chart = card.find("[data-bar-chart]")
      expect(JSON.parse(chart["data-chart-labels"]).size).to eq 24
      expect(JSON.parse(chart["data-chart-values"])[9]).to eq 3
      expect(card).to have_text "26.11.2026 · pro Stunde"
      expect(card).not_to have_text "Ø"
      expect(card).not_to have_link(t_res("timeline.prev_day"))

      next_link = card.find_link(t_res("timeline.next_day"))
      expect(query_of(next_link[:href])).to eq("view" => "hourly", "day" => "2026-11-27", "language" => "de")
    end

    it "links back to the previous day from the last day" do
      card = tab("view=hourly&day=2026-11-27").find("#mitmachbox-results-timeline")

      expect(query_of(card.find_link(t_res("timeline.prev_day"))[:href])).to eq("view" => "hourly", "day" => "2026-11-26")
      expect(card).not_to have_link(t_res("timeline.next_day"))
    end

    it "switches the view by the chips and keeps the filter" do
      card = tab("language=de").find("#mitmachbox-results-timeline")

      expect(query_of(card.find_link(t_res("timeline.chip_hourly"))[:href]))
        .to eq("view" => "hourly", "day" => "2026-11-27", "language" => "de")

      hourly_card = tab("language=de&view=hourly&day=2026-11-26").find("#mitmachbox-results-timeline")
      expect(query_of(hourly_card.find_link(t_res("timeline.chip_daily"))[:href])).to eq("language" => "de")
    end
  end

  describe "live badge" do
    def live_element(page)
      page.find("#mitmachbox-results-live", visible: :all)
    end

    context "while the survey is live" do
      before { allow(results_resource).to receive(:find).and_return(results.merge("live_now" => true)) }

      it "shows the badge and starts the minute refresh on the current URL with filter and view" do
        page = tab("language=de&view=hourly&day=2026-11-26")
        live = live_element(page)

        expect(live).to have_text "Live · aktualisiert jede Minute"
        expect(live["data-controller"]).to eq "adm-auto-refresh"
        expect(live["data-adm-auto-refresh-active-value"]).to eq "true"
        expect(live["data-adm-auto-refresh-start-at-value"]).to be_nil

        url = URI.parse(live["data-adm-auto-refresh-url-value"])
        expect(url.path).to eq tab_path
        expect(Rack::Utils.parse_query(url.query)).to eq("language" => "de", "view" => "hourly", "day" => "2026-11-26", "version" => "5", "refresh" => "1")
      end

      it "leaves the raw request URL out of the refresh URL" do
        live = live_element(tab("language=de&evil=1"))

        expect(live["data-adm-auto-refresh-url-value"]).not_to include("evil")
      end

      it "drops the latency hint" do
        expect(tab).not_to have_text t_res("latency_hint")
      end
    end

    context "when the survey is not live" do
      it "keeps the latency hint and renders an empty wrapper without a controller" do
        page = tab
        live = live_element(page)

        expect(page).to have_text t_res("latency_hint")
        expect(live.text).to be_blank
        expect(live["data-controller"]).to be_nil
      end
    end

    context "when it goes live in 20 minutes" do
      let(:live_from) { 20.minutes.from_now.utc.iso8601 }

      before { allow(results_resource).to receive(:find).and_return(results.merge("live_from" => live_from)) }

      it "shows no badge but waits for the start" do
        live = live_element(tab)

        expect(live.text).to be_blank
        expect(live["data-controller"]).to eq "adm-auto-refresh"
        expect(live["data-adm-auto-refresh-active-value"]).to eq "false"
        expect(Time.iso8601(live["data-adm-auto-refresh-start-at-value"])).to be_within(1.second).of(Time.iso8601(live_from))
        expect(live["data-adm-auto-refresh-url-value"]).to start_with tab_path
      end
    end

    context "when it goes live in more than an hour" do
      before do
        allow(results_resource).to receive(:find)
          .and_return(results.merge("live_from" => 3.hours.from_now.utc.iso8601))
      end

      it "starts nothing" do
        live = live_element(tab)

        expect(live["data-controller"]).to be_nil
        expect(live["data-adm-auto-refresh-start-at-value"]).to be_nil
      end
    end

    context "with an unreadable live_from" do
      before { allow(results_resource).to receive(:find).and_return(results.merge("live_from" => "tomorrow")) }

      it "starts nothing" do
        expect(live_element(tab)["data-controller"]).to be_nil
      end
    end

    context "when the start time has just passed and the platform answered from its cache" do
      before do
        allow(results_resource).to receive(:find)
          .and_return(results.merge("live_from" => 20.seconds.ago.utc.iso8601))
      end

      it "keeps waiting for a short while" do
        live = live_element(tab)

        expect(live["data-controller"]).to eq "adm-auto-refresh"
        expect(live["data-adm-auto-refresh-active-value"]).to eq "false"
      end
    end
  end

  describe "minute refresh (turbo stream)" do
    let(:stream_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

    def refresh(query = nil)
      get(query ? "#{tab_path}?#{query}&refresh=1" : refresh_path, headers: stream_headers)
      Capybara.string(response.body)
    end

    def stream_targets(page, action = "replace")
      page.all("turbo-stream[action='#{action}']", visible: :all).map { |stream| stream[:target] }
    end

    # The HTML inside the <template> of the stream with this target, as a page
    # (Nokogiri's HTML parser does not look into <template>).
    def stream_html(target)
      match = response.body.match(%r{<turbo-stream action="replace" target="#{Regexp.escape(target)}"><template>(.*?)</template></turbo-stream>}m)
      expect(match).to be_present, "no replace stream for #{target}"
      Capybara.string(match[1])
    end

    def streams
      response.body.scan(%r{<turbo-stream action="(\w+)" target="([^"]+)"><template>(.*?)</template></turbo-stream>}m)
              .map { |action, target, html| { action: action, target: target, html: html } }
    end

    describe "the marker refresh=1" do
      let(:redirect_follow_headers) { { "Accept" => "text/vnd.turbo-stream.html, text/html" } }

      it "is what makes the tab answer with the stream" do
        get "#{tab_path}?language=de&version=5&refresh=1", headers: stream_headers

        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq "text/vnd.turbo-stream.html"
        expect(response.body).to include 'target="mitmachbox-results-summary"'
      end

      it "is needed: a turbo-stream GET without it answers with the whole page" do
        get tab_path, headers: stream_headers

        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq "text/html"
        expect(response.body).to include "<html"
        expect(response.body).not_to include "<turbo-stream"
      end

      it "is needed with turbo stream and html in Accept, the way Turbo follows a redirect" do
        get "#{tab_path}?version=5", headers: redirect_follow_headers

        expect(response.media_type).to eq "text/html"
        expect(Capybara.string(response.body)).to have_css("#mitmachbox-results-summary")
      end

      it "is not taken for a marker unless it is 1" do
        get "#{tab_path}?refresh=0", headers: stream_headers

        expect(response.media_type).to eq "text/html"
      end

      it "does not turn a plain HTML request into a stream" do
        get refresh_path

        expect(response.media_type).to eq "text/html"
        expect(response.body).not_to include "<turbo-stream"
      end

      it "keeps the 204 for an error of the platform on the refresh only" do
        allow(results_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError.new)

        get refresh_path, headers: stream_headers
        expect(response).to have_http_status(:no_content)

        get tab_path, headers: redirect_follow_headers
        expect(response).to have_http_status(:ok)
        expect(Capybara.string(response.body)).to have_text t_err("connection")
      end

      context "without the right to update the phase" do
        before do
          manager = create(:projekt_manager)
          create(:projekt_manager_assignment, :moderate, projekt: projekt_phase.projekt, projekt_manager: manager)
          login_as(manager.user)
        end

        it "answers the refresh with 403, no body and no flash" do
          get refresh_path, headers: stream_headers

          expect(response).to have_http_status(:forbidden)
          expect(response.body).to be_empty
          expect(flash).to be_empty
        end

        it "redirects a turbo-stream GET without the marker to the HTML page with the alert" do
          get tab_path, headers: redirect_follow_headers

          expect(response).to have_http_status(:redirect)
          expect(response.location).to end_with root_path
          expect(flash[:alert]).to be_present
        end
      end

      it "stays out of the filter form, the chips, the day links and the CSV link" do
        page = tab("language=de&view=hourly&day=2026-11-26&refresh=1")

        expect(page.all("form.mmb-results-filters input[type='hidden']", visible: :all).map { |input| input[:name] }).not_to include "refresh"
        expect(page).to have_no_css("[name='refresh']", visible: :all)
        links = page.all("a[href]").map { |link| link[:href] }.select { |href| href.include?(tab_path) || href.include?("export") }
        expect(links).to be_present
        expect(links.join).not_to include "refresh"
      end
    end

    it "answers with a turbo stream" do
      refresh

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "text/vnd.turbo-stream.html"
    end

    it "replaces the five kinds of target and nothing else" do
      page = refresh

      expect(stream_targets(page)).to include(
        "mitmachbox-results-live", "mitmachbox-results-summary", "mitmachbox-results-timeline",
        "mitmachbox-results-suspicious",
        "mitmachbox-question-11-figures", "mitmachbox-question-12-figures", "mitmachbox-question-13-figures"
      )
      expect(stream_targets(page)).to all(
        satisfy { |target| target.match?(/\Amitmachbox-(results-(live|summary|timeline|suspicious|empty)|question-\d+-figures)\z/) }
      )
      expect(page.all("turbo-stream", visible: :all).map { |stream| stream[:action] }.uniq).to eq ["replace"]
    end

    it "leaves the filter bar and the free-text frames alone, and brings question cards only into the placeholder" do
      refresh

      expect(response.body).not_to include "mmb-results-filters"
      expect(response.body).not_to include "shared--auto-submit-form"
      expect(response.body).not_to include "mitmachbox-open-answers-"
      expect(streams.map { |stream| stream[:target] }).not_to include("mitmachbox-results-questions", "mitmachbox-results-body")
      expect(streams.reject { |stream| stream[:target] == "mitmachbox-results-empty" })
        .to all(satisfy { |stream| stream[:html].exclude?("<section") })
    end

    it "carries the figures of the filtered view" do
      refresh("language=de&view=hourly&day=2026-11-26")

      expect(results_resource).to have_received(:find).with(survey_id, language: "de")
      expect(stream_html("mitmachbox-results-timeline")).to have_text "26.11.2026 · pro Stunde"
      expect(stream_html("mitmachbox-results-summary")).to have_text "40 Antworten"
      expect(stream_html("mitmachbox-question-11-figures")).to have_text "75 %"
    end

    it "brings the live badge and replaces it with an empty wrapper once the survey is no longer live" do
      allow(results_resource).to receive(:find).and_return(results.merge("live_now" => true))
      refresh
      live = stream_html("mitmachbox-results-live")
      expect(live).to have_text "Live · aktualisiert jede Minute"
      expect(live.find("#mitmachbox-results-live", visible: :all)["data-adm-auto-refresh-active-value"]).to eq "true"

      allow(results_resource).to receive(:find).and_return(results)
      refresh
      ended = stream_html("mitmachbox-results-live")
      expect(ended.find("#mitmachbox-results-live", visible: :all)["data-controller"]).to be_nil
      expect(ended).not_to have_text "Live"
    end

    it "fills the placeholder of a page that was opened empty with the whole body, once" do
      refresh

      expect(streams.count { |stream| stream[:target] == "mitmachbox-results-empty" }).to eq 1
      body = stream_html("mitmachbox-results-empty")
      expect(body).to have_css("#mitmachbox-results-summary", visible: :all)
      expect(body).to have_css("#mitmachbox-results-timeline", visible: :all)
      expect(body).to have_css("#mitmachbox-results-suspicious", visible: :all)
      expect(body.all("[id^='mitmachbox-question-'][id$='-figures']", visible: :all).size).to eq 3
      expect(body).to have_text "Wie gefällt Ihnen der Platz?"
    end

    it "puts the placeholder action first, so the targeted replaces then find their blocks" do
      refresh

      expect(streams.map { |stream| stream[:target] }.first).to eq "mitmachbox-results-empty"
    end

    it "does not touch the placeholder without answers, and the summary copes with zero" do
      allow(results_resource).to receive(:find)
        .and_return(results.merge("responses_total" => 0, "hourly" => [], "first_captured_at" => nil, "last_captured_at" => nil))

      refresh

      expect(response).to have_http_status(:ok)
      expect(streams.map { |stream| stream[:target] }).not_to include "mitmachbox-results-empty"
      expect(streams.map { |stream| stream[:target] }).to include "mitmachbox-results-live"
    end

    it "escapes a question prompt that contains markup in the body" do
      markup = single_question.merge("prompt" => "<script>alert(1)</script>")
      allow(results_resource).to receive(:find).and_return(results.merge("questions" => [markup]))

      refresh

      expect(response.body).not_to include "<script>alert(1)</script>"
      expect(response.body).to include "&lt;script&gt;alert(1)&lt;/script&gt;"
    end

    it "goes through the cache like the page" do
      store = ActiveSupport::Cache::MemoryStore.new
      allow(Rails).to receive(:cache).and_return(store)

      tab
      refresh
      refresh

      expect(results_resource).to have_received(:find).once
    end

    context "when the platform is down" do
      before { allow(results_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError.new) }

      it "answers 204 without a body or a flash" do
        get refresh_path, headers: stream_headers

        expect(response).to have_http_status(:no_content)
        expect(response.body).to be_empty
        expect(flash).to be_empty
      end
    end

    it "answers 204 for every platform error, a refused filter included" do
      [Mitmachbox::ApiError.new(http_status: 400), Mitmachbox::ApiError.new(http_status: 503),
       Mitmachbox::ForbiddenError.new(http_status: 403, api_code: "foreign_project")].each do |error|
        allow(results_resource).to receive(:find).and_raise(error)

        get "#{tab_path}?language=tr&refresh=1", headers: stream_headers

        expect(response).to have_http_status(:no_content)
        expect(response.body).to be_empty
        expect(flash).to be_empty
      end
    end

    it "answers 204 without a published version" do
      allow(results_resource).to receive(:find).and_return(results.merge("version" => nil))

      get refresh_path, headers: stream_headers

      expect(response).to have_http_status(:no_content)
    end

    it "is not available to a projekt manager who may not edit the phase" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :moderate, projekt: projekt_phase.projekt, projekt_manager: manager)
      login_as(manager.user)

      get refresh_path, headers: stream_headers

      expect(response).to have_http_status(:forbidden)
      expect(response.body).to be_empty
      expect(response.headers["Location"]).to be_nil
      expect(flash).to be_empty
      expect(results_resource).not_to have_received(:find)
    end

    it "keeps the redirect with the alert when the same manager submits a form (turbo stream first in Accept)" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :moderate, projekt: projekt_phase.projekt, projekt_manager: manager)
      login_as(manager.user)

      patch mitmachbox_survey_state_adm_projekts_phase_path(projekt_phase),
            headers: { "Accept" => "text/vnd.turbo-stream.html, text/html, application/xhtml+xml" }

      expect(response).to have_http_status(:redirect)
      expect(flash[:alert]).to eq I18n.t("adm.not_authorized", locale: manager.user.locale.presence || I18n.default_locale)
    end

    it "keeps the redirect with the alert for the same manager on the HTML page" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :moderate, projekt: projekt_phase.projekt, projekt_manager: manager)
      login_as(manager.user)

      get tab_path

      expect(response).to have_http_status(:redirect)
      expect(flash[:alert]).to eq I18n.t("adm.not_authorized", locale: manager.user.locale.presence || I18n.default_locale)
      expect(results_resource).not_to have_received(:find)
    end
  end

  describe "errors" do
    it "goes back to the tab without filter and says so when the platform refuses a filter it no longer knows" do
      allow(results_resource).to receive(:find).and_raise(Mitmachbox::ApiError.new(http_status: 400))

      get "#{tab_path}?language=tr&view=hourly"

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq t_res("filter_reset_notice")
    end

    it "renders a 400 inline when no filter is set, view and day alone are no filter" do
      allow(results_resource).to receive(:find).and_raise(Mitmachbox::ApiError.new(http_status: 400))

      page = tab("view=hourly&day=2026-11-26")

      expect(response).to have_http_status(:ok)
      expect(page).to have_text t_err("generic")
    end

    it "renders a connection error inline" do
      allow(results_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError.new)

      expect(tab).to have_text t_err("connection")
    end

    it "says on the tab that the survey is in no project of this instance" do
      allow(results_resource).to receive(:find)
        .and_raise(Mitmachbox::ForbiddenError.new(http_status: 403, api_code: "foreign_project"))

      page = tab

      expect(response).to have_http_status(:ok)
      expect(page).to have_text t_err("deployment_foreign_project")
      expect(page).not_to have_text t_err("foreign_project")
    end
  end

  describe "without answers" do
    let(:responses_total) { 0 }
    let(:by_source) { { "device" => 0, "web" => 0 } }
    let(:hourly) { [] }
    let(:daily) { { "from" => "2026-11-14", "to" => "2026-11-27", "counts" => [0] * 14 } }

    before do
      allow(results_resource).to receive(:find)
        .and_return(results.merge("first_captured_at" => nil, "last_captured_at" => nil))
    end

    it "names the earlier versions and the CSV export when no filter is set" do
      page = tab

      expect(page).to have_text t_res("empty_no_answers")
      expect(page).to have_link(t_res("export_button"), href: mitmachbox_results_export_adm_projekts_phase_path(projekt_phase))
      expect(page).not_to have_css("#mitmachbox-results-summary")
      expect(page).not_to have_css("[id^='mitmachbox-question-']")
    end

    it "holds the empty state in a placeholder that the refresh can fill" do
      page = tab

      placeholder = page.find("#mitmachbox-results-empty")
      expect(placeholder).to have_text t_res("empty_no_answers")
      expect(page).to have_css("#mitmachbox-results-live", visible: :all)
    end

    it "holds the filtered empty state in the placeholder as well" do
      expect(tab("language=de").find("#mitmachbox-results-empty")).to have_text t_res("empty_filtered")
    end

    it "says that the filter has no answers and offers to reset it" do
      page = tab("language=de")

      expect(page).to have_text "Für diesen Filter liegen keine Antworten vor."
      expect(page).to have_link("Filter zurücksetzen", href: tab_path)
      expect(page).not_to have_text t_res("empty_no_answers")
    end
  end

  describe "without a published version" do
    let(:results) do
      { "version" => nil, "basis" => "confirmed", "confirmation_counts" => { "all" => 0, "confirmed" => 0 },
        "responses_total" => 0, "responses_total_by_source" => { "device" => 0, "web" => 0 },
        "first_captured_at" => nil, "last_captured_at" => nil, "daily" => nil, "hourly" => [], "channels" => [],
        "languages" => [], "questions" => [], "live_now" => false, "live_from" => nil }
    end

    it "keeps the empty state" do
      page = tab

      expect(page).to have_text t_res("empty_title")
      expect(page).to have_text t_res("empty_text")
    end
  end

  describe "cache" do
    let(:store) { ActiveSupport::Cache::MemoryStore.new }

    before { allow(Rails).to receive(:cache).and_return(store) }

    it "asks the platform once for two requests within 50 seconds" do
      tab
      tab

      expect(results_resource).to have_received(:find).once
    end

    it "asks again for another filter" do
      tab
      tab("language=de")

      expect(results_resource).to have_received(:find).twice
    end

    it "does not keep a failure" do
      allow(results_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError.new)
      tab
      allow(results_resource).to receive(:find).and_return(results)

      expect(tab).to have_text "40 Antworten"
    end
  end

  describe "suspicious duplicates" do
    let(:web_group) do
      { "kind" => "web", "device_serial" => nil, "count" => 4, "first_at" => "2026-11-23T10:00:00Z",
        "last_at" => "2026-11-23T15:00:00Z" }
    end
    let(:box_group) do
      { "kind" => "box", "device_serial" => "MMB-DEV-0001", "count" => 3, "first_at" => "2026-11-24T09:00:00Z",
        "last_at" => "2026-11-24T09:01:00Z" }
    end
    let(:groups) { [web_group, box_group] }
    let(:extra_count) { 5 }
    let(:suspicious) do
      { "min_group" => 3, "series_gap_seconds" => 30, "extra_count" => extra_count, "groups" => groups }
    end
    let(:remove_path) { adm_projekts_phase_mitmachbox_suspicious_responses_path(projekt_phase) }

    def block_of(page)
      page.find("#mitmachbox-results-suspicious", visible: :all)
    end

    context "with a web and a box group" do
      it "shows the head, both explanations, both rows and the button with the confirm text" do
        page = tab
        notice = block_of(page)

        expect(notice).to have_text "2 auffällige Häufungen"
        expect(notice).to have_text "Online: Mindestens 3 Antworten kamen am selben Tag aus derselben Verbindung und demselben Browser."
        expect(notice).to have_text "An der Box: Mindestens 3 Durchläufe mit denselben Antworten kamen direkt hintereinander, jeder höchstens 30 Sekunden nach dem vorigen."
        expect(notice).to have_text "4 Antworten online am 23.11.2026"
        expect(notice).to have_text "3 gleiche Durchläufe an Box MMB-DEV-0001 am 24.11.2026"

        form = notice.find("form[action='#{remove_path}']")
        expect(form["data-turbo-confirm"]).to eq t_res("suspicious.confirm", n: 5)
        expect(form["data-turbo-confirm"]).to include "die 5 weiteren"
        expect(form).to have_button "Mehrfache entfernen (5)"
        expect(form.find("input[name='_method']", visible: :all).value).to eq "delete"
        expect(notice).to have_css("[role='status']")
        expect(notice).not_to have_css("[role='alert']")
      end

      it "reads the dates in the box's time zone" do
        late = web_group.merge("first_at" => "2026-11-23T23:30:00Z")
        allow(suspicious_resource).to receive(:find).and_return(suspicious.merge("groups" => [late]))

        expect(block_of(tab)).to have_text "am 24.11.2026"
      end

      it "carries the filter into the removal form, so the redirect keeps it" do
        page = tab("language=de&basis=confirmed&view=hourly&day=2026-11-26")
        form = block_of(page).find("form[action='#{remove_path}']")
        hidden = form.all("input[type='hidden']", visible: :all).to_h { |input| [input[:name], input[:value]] }

        expect(hidden).to include("language" => "de", "basis" => "confirmed", "view" => "hourly", "day" => "2026-11-26")
      end

      it "is no Turbo frame: the removal follows the redirect as a visit" do
        expect(block_of(tab)).not_to have_css("turbo-frame", visible: :all)
      end
    end

    context "with one group only" do
      let(:groups) { [web_group] }
      let(:extra_count) { 3 }

      it "says 1 auffällige Häufung and shows no box explanation" do
        notice = block_of(tab)

        expect(notice).to have_text "1 auffällige Häufung"
        expect(notice).not_to have_text "2 auffällige"
        expect(notice).to have_text "Online: Mindestens"
        expect(notice).not_to have_text "An der Box:"
      end
    end

    context "with box groups only" do
      let(:groups) { [box_group] }

      it "shows no online explanation" do
        notice = block_of(tab)

        expect(notice).to have_text "An der Box:"
        expect(notice).not_to have_text "Online: Mindestens"
      end
    end

    it "escapes a device serial that contains markup" do
      tricky = box_group.merge("device_serial" => "<b>x</b>")
      allow(suspicious_resource).to receive(:find).and_return(suspicious.merge("groups" => [tricky]))

      tab

      expect(response.body).not_to include "<b>x</b>"
      expect(response.body).to include "&lt;b&gt;x&lt;/b&gt;"
    end

    context "without extra responses" do
      let(:groups) { [] }
      let(:extra_count) { 0 }

      it "keeps the block, empty" do
        page = tab

        expect(block_of(page).text).to be_blank
        expect(page).not_to have_css("#mitmachbox-results-suspicious form", visible: :all)
      end
    end

    context "when the duplicates call fails" do
      before { allow(suspicious_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError.new) }

      it "renders the results without the notice and without an error" do
        page = tab

        expect(response).to have_http_status(:ok)
        expect(page).to have_text "40 Antworten"
        expect(block_of(page).text).to be_blank
        expect(page).not_to have_text t_err("connection")
      end

      it "leaves the minute refresh intact, with an empty block" do
        get refresh_path, headers: { "Accept" => "text/vnd.turbo-stream.html" }

        expect(response).to have_http_status(:ok)
        expect(response.body).to include "mitmachbox-results-summary"
        expect(response.body).to include "mitmachbox-results-suspicious"
        expect(response.body).not_to include "Mehrfache entfernen"
      end
    end

    context "when the results fail" do
      it "does not ask for duplicates" do
        allow(results_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError.new)

        tab

        expect(suspicious_resource).not_to have_received(:find)
      end
    end

    describe "removing the duplicates" do
      let(:turbo_headers) { { "Accept" => "text/vnd.turbo-stream.html, text/html, application/xhtml+xml" } }

      before { allow(suspicious_resource).to receive(:remove).and_return("removed" => 5) }

      it "shows the success flash on the tab Turbo follows the redirect to" do
        delete remove_path, headers: turbo_headers
        expect(response).to have_http_status(:redirect)

        get response.location, headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }

        expect(response.media_type).to eq "text/html"
        expect(response.body).not_to include "<turbo-stream"
        expect(Capybara.string(response.body)).to have_text "5 mehrfache Antworten entfernt."
        expect(Capybara.string(response.body)).to have_css("#mitmachbox-results-summary")
      end

      it "shows the failure flash as well" do
        allow(suspicious_resource).to receive(:remove).and_raise(Mitmachbox::ConnectionError.new)

        delete remove_path, headers: turbo_headers
        get response.location, headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }

        expect(Capybara.string(response.body)).to have_text I18n.t("adm.projekts.phases.mitmachbox_results.suspicious.failed", locale: :de)
      end
    end

    it "fills the block in the minute refresh" do
      get refresh_path, headers: { "Accept" => "text/vnd.turbo-stream.html" }
      match = response.body.match(%r{<turbo-stream action="replace" target="mitmachbox-results-suspicious"><template>(.*?)</template></turbo-stream>}m)
      expect(match).to be_present
      notice = Capybara.string(match[1])

      expect(notice).to have_css("#mitmachbox-results-suspicious", visible: :all)
      expect(notice).to have_text "2 auffällige Häufungen"
      expect(notice).to have_button "Mehrfache entfernen (5)"
    end

    it "fills the block when the first answers arrive on a page that was opened empty" do
      get refresh_path, headers: { "Accept" => "text/vnd.turbo-stream.html" }
      body = response.body.match(%r{<turbo-stream action="replace" target="mitmachbox-results-empty"><template>(.*?)</template></turbo-stream>}m)

      expect(body).to be_present
      expect(Capybara.string(body[1])).to have_button "Mehrfache entfernen (5)"
    end

    it "goes through the cache with the survey's other figures" do
      store = ActiveSupport::Cache::MemoryStore.new
      allow(Rails).to receive(:cache).and_return(store)

      tab
      tab

      expect(suspicious_resource).to have_received(:find).with(survey_id).once
    end
  end

  describe "preconditions" do
    it "points to the overview when the phase has no survey" do
      projekt_phase.update_columns(mitmachbox_survey_id: nil)

      expect(tab).to have_text I18n.t("adm.projekts.phases.mitmachbox_overview.setup_first", locale: :de)
      expect(results_resource).not_to have_received(:find)
    end
  end

  describe "CSV export" do
    let(:export_path) { mitmachbox_results_export_adm_projekts_phase_path(projekt_phase) }

    it "still sends the CSV of all versions" do
      get export_path

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "text/csv"
      expect(response.body).to eq "a;b\n1;2\n"
      expect(results_resource).to have_received(:export_csv).with(survey_id)
    end

    it "is not available to a projekt manager who may not edit the phase" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :moderate, projekt: projekt_phase.projekt, projekt_manager: manager)
      login_as(manager.user)

      get export_path

      expect(response).to have_http_status(:redirect)
      expect(results_resource).not_to have_received(:export_csv)
    end
  end

  describe "free texts" do
    let(:open_question) do
      { "id" => 14, "position" => 4, "prompt" => "Was noch?", "question_type" => "single_choice", "required" => false,
        "answered" => 20, "reached" => 40, "open_answer_count" => 5,
        "options" => [{ "id" => 141, "position" => 1, "label" => "Sonstiges", "open_answer" => true, "count" => 20,
                        "count_by_source" => { "device" => 10, "web" => 10 } }] }
    end
    let(:questions) { [single_question, open_question] }
    let(:stream_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }
    let(:export_path) { export_adm_projekts_phase_mitmachbox_open_answers_path(projekt_phase) }

    it "puts a lazy frame, folded, after the figures of a question with an open answer option, and none elsewhere" do
      page = tab

      expect(page).to have_css("turbo-frame#mitmachbox-open-answers-14[loading='lazy']", count: 1, visible: :all)
      expect(page).to have_no_css("turbo-frame#mitmachbox-open-answers-11", visible: :all)
      card = page.find("#mitmachbox-question-14-figures").find(:xpath, "..")
      expect(card).to have_css("details.kern-accordion:not([open]) turbo-frame#mitmachbox-open-answers-14", visible: :all)
      expect(card.find("details.kern-accordion summary")).to have_text t_res("open_answers.toggle")
      expect(card.find("details.kern-accordion")[:ontoggle]).to include("setAttribute('loading', 'eager')")
      expect(page).to have_no_css("#mitmachbox-question-14-figures turbo-frame", visible: :all)
    end

    it "points the frame at the index with the question and the filter, and nothing else" do
      page = tab("channel=loc:Rathaus&language=de&basis=confirmed&view=hourly")

      src = page.find("turbo-frame#mitmachbox-open-answers-14", visible: :all)[:src]
      expect(URI.parse(src).path).to eq adm_projekts_phase_mitmachbox_open_answers_path(projekt_phase)
      expect(query_of(src)).to eq("question_id" => "14", "channel" => "loc:Rathaus", "language" => "de")
    end

    it "leaves the frame without a filter out of the URL" do
      expect(query_of(tab.find("turbo-frame#mitmachbox-open-answers-14", visible: :all)[:src])).to eq("question_id" => "14")
    end

    it "names both downloads the same way" do
      downloads = tab.find("#mitmachbox-results-downloads")

      answers_path = mitmachbox_results_export_adm_projekts_phase_path(projekt_phase)
      expect(downloads).to have_css("a[href='#{answers_path}']", text: "Alle Antworten als CSV")
      expect(downloads).to have_css("a[href='#{export_path}']", text: "Freitexte als CSV")
    end

    it "calls the free texts Freitexte, as the evaluation does" do
      expect(t_res("open_answers.toggle")).to eq "Freitexte lesen und moderieren"
      expect(t_res("open_answers.title", n: 3)).to eq "Freitexte (3)"
      expect(t_res("open_answers.title_hidden", visible: 13, hidden: 1))
        .to eq "Freitexte (13 sichtbar, 1 ausgeblendet)"
      expect(t_res("downloads.open_title")).to eq "Freitexte"
      expect(I18n.t("adm.projekts.projekts.evaluation.mitmachbox.titles.open_answer_themes", locale: :de))
        .to eq "Themen aus Freitexten"
    end

    it "offers the button for the free texts only when a question has an open answer option" do
      page = tab
      expect(page.find("#mitmachbox-results-downloads")).to have_css("a[href='#{export_path}']", text: t_res("open_answers.export_button"))

      allow(results_resource).to receive(:find).and_return(results.merge("questions" => [single_question]))
      page = tab
      expect(page).to have_no_css("a", text: t_res("open_answers.export_button"))
      expect(page).to have_no_css("turbo-frame[id^='mitmachbox-open-answers-']", visible: :all)
    end

    it "leaves the downloads out of the minute refresh's summary, and no frame outside the placeholder" do
      get refresh_path, headers: stream_headers

      match = response.body.match(%r{<turbo-stream action="replace" target="mitmachbox-results-summary"><template>(.*?)</template></turbo-stream>}m)
      expect(match).to be_present
      expect(Capybara.string(match[1])).to have_no_css("a[href='#{export_path}']")
      expect(response.body).not_to include 'target="mitmachbox-results-downloads"'
      # Only the placeholder of a page opened without answers receives the question cards, and with them the frames.
      refreshed = response.body.scan(%r{<turbo-stream action="replace" target="([^"]+)"><template>(.*?)</template></turbo-stream>}m)
      expect(refreshed.reject { |target, _| target == "mitmachbox-results-empty" }.map(&:last).join).not_to include "turbo-frame"
    end
  end

  describe "final review fixes" do
    let(:stream_headers) { { "Accept" => "text/vnd.turbo-stream.html" } }

    def streams
      response.body.scan(%r{<turbo-stream action="(\w+)" target="([^"]+)"><template>(.*?)</template></turbo-stream>}m)
              .map { |action, target, html| { action: action, target: target, html: html } }
    end

    describe "Turbo's snapshot cache (M4)" do
      it "keeps the tab out of it, so a restored page cannot show old figures or a moved frame" do
        page = tab

        expect(page).to have_css("meta[name='turbo-cache-control'][content='no-cache']", visible: :all)
      end
    end

    describe "a basis filter without confirmation counts (M5)" do
      it "renders the tab and the basis select" do
        allow(results_resource).to receive(:find).and_return(results.except("confirmation_counts"))

        page = tab("basis=confirmed")

        expect(response).to have_http_status(:ok)
        expect(page).to have_select("mitmachbox-results-basis")
        expect(results_resource).to have_received(:find).with(survey_id, basis: "confirmed")
      end
    end

    describe "a new published version during a live window (M6)" do
      let(:new_question) do
        single_question.merge("id" => 21, "prompt" => "Neue Frage zur neuen Fassung?")
      end
      let(:new_results) do
        results.merge("version" => results["version"].merge("id" => 6, "version_number" => 3), "questions" => [new_question])
      end

      it "names the version on the question wrapper and in the refresh URL" do
        allow(results_resource).to receive(:find).and_return(results.merge("live_now" => true))

        page = tab

        expect(page.find("#mitmachbox-results-questions")["data-version-id"]).to eq "5"
        url = page.find("#mitmachbox-results-live", visible: :all)["data-adm-auto-refresh-url-value"]
        expect(Rack::Utils.parse_query(URI.parse(url).query)).to include("version" => "5")
      end

      it "replaces the whole wrapper of the cards when the page shows another version" do
        allow(results_resource).to receive(:find).and_return(new_results)

        get "#{tab_path}?version=5&refresh=1", headers: stream_headers

        targets = streams.map { |stream| stream[:target] }
        expect(targets).to include("mitmachbox-results-questions", "mitmachbox-results-downloads", "mitmachbox-results-live", "mitmachbox-results-summary")
        expect(targets.grep(/\Amitmachbox-question-\d+-figures\z/)).to be_empty
        wrapper = Capybara.string(streams.find { |stream| stream[:target] == "mitmachbox-results-questions" }[:html])
        expect(wrapper.find("#mitmachbox-results-questions")["data-version-id"]).to eq "6"
        expect(wrapper).to have_text "Neue Frage zur neuen Fassung?"
        expect(wrapper).to have_css("#mitmachbox-question-21-figures")
      end

      it "hands the next refresh the new version" do
        allow(results_resource).to receive(:find).and_return(new_results.merge("live_now" => true))

        get "#{tab_path}?version=5&refresh=1", headers: stream_headers

        live = Capybara.string(streams.find { |stream| stream[:target] == "mitmachbox-results-live" }[:html])
        url = live.find("#mitmachbox-results-live", visible: :all)["data-adm-auto-refresh-url-value"]
        expect(Rack::Utils.parse_query(URI.parse(url).query)).to include("version" => "6")
      end

      it "replaces only the figures while the version is the one on the page" do
        get "#{tab_path}?version=5&refresh=1", headers: stream_headers

        targets = streams.map { |stream| stream[:target] }
        expect(targets).not_to include "mitmachbox-results-questions"
        expect(targets).to include "mitmachbox-question-11-figures"
      end

      it "treats a page without a version as current" do
        get refresh_path, headers: stream_headers

        expect(streams.map { |stream| stream[:target] }).not_to include "mitmachbox-results-questions"
      end
    end

    describe "the filter bar once answers arrive (M7)" do
      context "when the page was opened without answers and with one channel and one language" do
        let(:responses_total) { 0 }
        let(:by_source) { { "device" => 0, "web" => 0 } }
        let(:hourly) { [] }

        before { allow(results_resource).to receive(:find).and_return(results.merge("first_captured_at" => nil, "last_captured_at" => nil)) }

        it "holds an empty wrapper for the bar next to the placeholder" do
          page = tab

          expect(page).to have_css("#mitmachbox-results-filters", visible: :all)
          expect(page.find("#mitmachbox-results-filters", visible: :all).text).to be_blank
          expect(page).to have_no_css(".mmb-results-filters")
        end
      end

      it "does not add the wrapper when the bar is there already" do
        allow(results_resource).to receive(:find).and_return(results.merge("channels" => [web_channel, box_channel]))

        page = tab

        expect(page).to have_no_css("#mitmachbox-results-filters", visible: :all)
        expect(page).to have_css("form.mmb-results-filters")
      end

      it "adds the wrapper to a page that has answers from one place only, and no bar" do
        page = tab

        expect(page).to have_css(".mmb-results-filters", count: 0)
        expect(page).to have_css("#mitmachbox-results-summary")
        expect(page.find("#mitmachbox-results-filters", visible: :all).text).to be_blank
        expect(page.all("#mitmachbox-results-filters", visible: :all).size).to eq 1
      end

      it "brings the bar to such a page once the refresh finds a second place" do
        page = tab
        expect(page).to have_css("#mitmachbox-results-filters", visible: :all)
        expect(page).to have_no_css("#mitmachbox-results-empty", visible: :all)

        allow(results_resource).to receive(:find).and_return(results.merge("channels" => [web_channel, box_channel]))
        get refresh_path, headers: stream_headers

        filters = streams.select { |stream| stream[:target] == "mitmachbox-results-filters" }
        expect(filters.size).to eq 1
        expect(Capybara.string(filters.first[:html])).to have_select("mitmachbox-results-channel")
      end

      it "brings the bar into the wrapper once the refresh finds answers from several places" do
        allow(results_resource).to receive(:find).and_return(results.merge("channels" => [web_channel, box_channel]))

        get refresh_path, headers: stream_headers

        filters = streams.select { |stream| stream[:target] == "mitmachbox-results-filters" }
        expect(filters.size).to eq 1
        bar = Capybara.string(filters.first[:html])
        expect(bar).to have_css("form.mmb-results-filters")
        expect(bar).to have_select("mitmachbox-results-channel")
        expect(bar).to have_no_css("#mitmachbox-results-filters", visible: :all)
      end

      it "sends no bar while one channel and one language make it pointless" do
        get refresh_path, headers: stream_headers

        expect(streams.map { |stream| stream[:target] }).not_to include "mitmachbox-results-filters"
      end

      it "sends no bar while there are no answers yet" do
        allow(results_resource).to receive(:find)
          .and_return(results.merge("responses_total" => 0, "channels" => [web_channel, box_channel], "hourly" => []))

        get refresh_path, headers: stream_headers

        expect(streams.map { |stream| stream[:target] }).not_to include "mitmachbox-results-filters"
      end
    end

    describe "errors of the results CSV (M8)" do
      let(:export_path) { mitmachbox_results_export_adm_projekts_phase_path(projekt_phase) }

      it "goes back to the results tab with the tab's own error text" do
        allow(results_resource).to receive(:export_csv).and_raise(Mitmachbox::ConnectionError.new)

        get export_path

        expect(response).to redirect_to(tab_path)
        expect(flash[:alert]).to eq t_err("connection")
      end

      it "explains a survey of no project of this instance with the tab's sentence" do
        allow(results_resource).to receive(:export_csv)
          .and_raise(Mitmachbox::ForbiddenError.new(http_status: 403, api_code: "foreign_project"))

        get export_path

        expect(response).to redirect_to(tab_path)
        expect(flash[:alert]).to eq t_err("deployment_foreign_project")
      end
    end

    describe "a question type this client does not know (M9)" do
      let(:new_type_question) { single_question.merge("question_type" => "ranking") }

      before { allow(results_resource).to receive(:find).and_return(results.merge("questions" => [new_type_question])) }

      it "renders the card like a single choice question, without a type" do
        page = tab

        expect(response).to have_http_status(:ok)
        section = page.find("section", text: "Wie gefällt Ihnen der Platz?")
        expect(section).to have_text "75 %"
        expect(section).to have_text "40 von 40 haben geantwortet."
        expect(section.find(".mmb-question-meta").text).to eq "Pflicht"
      end

      it "refreshes the figures" do
        get refresh_path, headers: stream_headers

        expect(response).to have_http_status(:ok)
        expect(streams.map { |stream| stream[:target] }).to include "mitmachbox-question-11-figures"
      end
    end

    describe "the timeline chart (recommendation 4)" do
      it "has a text alternative with the chart's title" do
        page = tab

        canvas = page.find("#mitmachbox-results-timeline canvas")
        expect(canvas[:role]).to eq "img"
        expect(canvas["aria-label"]).to eq "#{t_res('timeline.card_title')}: 14.11. – 27.11.2026 · pro Tag"
      end

      it "names the day in the hourly view" do
        page = tab("view=hourly&day=2026-11-26")

        expect(page.find("#mitmachbox-results-timeline canvas")["aria-label"]).to include "26.11.2026 · pro Stunde"
      end
    end
  end
end

require "rails_helper"

# The cross tabs block of the Mitmachbox section in the admin page (admin_tools:
# picker, remove buttons, note for dropped tables), the public footer and the
# PDF (tables only).
describe "adm/projekts/projekts/evaluation/_mitmachbox_phase_section cross tabs", type: :view do
  let(:partial) { "adm/projekts/projekts/evaluation/mitmachbox_phase_section" }
  let(:phase_id) { 31 }
  let(:shades) { ["#0E7490", "#0891B2", "#06B6D4", "#22D3EE", "#67E8F9", "#CFFAFE"] }

  let(:questions) do
    [
      { "id" => 11, "position" => 1, "prompt" => "Wie gefällt Ihnen der Platz?", "question_type" => "single_choice",
        "answered" => 40, "reached" => 40, "open_answer_count" => 0,
        "options" => [{ "id" => 111, "position" => 1, "label" => "Gut", "count" => 30 },
                      { "id" => 112, "position" => 2, "label" => "Schlecht", "count" => 10 }] },
      { "id" => 12, "position" => 2, "prompt" => "Wie alt sind Sie?", "question_type" => "single_choice",
        "answered" => 40, "reached" => 40, "open_answer_count" => 0,
        "options" => [{ "id" => 121, "position" => 1, "label" => "Unter 30", "count" => 20 }] },
      { "id" => 13, "position" => 3, "prompt" => "Was fehlt?", "question_type" => "free_text",
        "answered" => 5, "reached" => 40, "open_answer_count" => 5, "options" => [] }
    ]
  end
  let(:report_questions) do
    [{ "id" => 11, "lineage_key" => "k-place", "demographic" => false },
     { "id" => 12, "lineage_key" => "k-age", "demographic" => true },
     { "id" => 13, "lineage_key" => "k-text", "demographic" => false }]
  end
  let(:table) do
    { "question" => "k-place", "by" => "channel", "question_id" => 11,
      "question_prompt" => "Wie gefällt Ihnen der Platz?", "multiple_choice" => false, "by_label" => "Erhebungsort",
      "options" => [{ "id" => 111, "label" => "Gut" }, { "id" => 112, "label" => "Schlecht" }],
      "rows" => [{ "key" => "web", "label" => "Online", "n" => 20, "counts" => [16, 4] },
                 { "key" => "loc:rathaus", "label" => "Mitmachbox · Rathaus", "n" => 6, "counts" => [2, 4] }],
      "highlight" => nil }
  end
  let(:crosstabs) { [table] }
  let(:report_extra) { { "crosstabs_removed" => 0, "max_pinned" => 12 } }
  let(:stats) do
    { "linked" => true, "published" => true, "survey_id" => 7, "responses_total" => 40, "responses_device" => 30,
      "responses_web" => 10, "places_count" => 1, "days_count" => 3, "languages_count" => 1, "open_text_count" => 5,
      "results" => { "version" => { "id" => 5 }, "responses_total" => 40, "questions" => questions },
      "report" => { "questions" => report_questions, "crosstabs" => crosstabs }.merge(report_extra) }
  end
  let(:phase) do
    { "phase_id" => phase_id, "phase_title" => "Marktplatz", "phase_type" => "ProjektPhase::MitmachboxPhase",
      "stats" => stats }
  end
  let(:extra) { {} }

  around { |example| I18n.with_locale(:de, &example) }

  before { allow(view).to receive(:request).and_return(double(path: "/adm/projekts/phases/#{phase_id}/evaluation")) }

  def render_section(**locals)
    render partial: partial, locals: { phase: phase, accent_color: "#0E7490", accent_light_color: "#CFFAFE",
                                       accent_shades: shades }.merge(extra).merge(locals)
    Capybara.string(rendered)
  end

  def crosstabs_block(page)
    page.find("section[data-section='crosstabs']")
  end

  describe "a pinned table" do
    let(:page) { render_section }

    it "shows the title, the groups with their n and the share of each option" do
      block = crosstabs_block(page)

      expect(block).to have_css("h4", text: "Wie gefällt Ihnen der Platz? nach Erhebungsort")
      expect(block).to have_css("th[scope='col']", text: "Gruppe")
      expect(block).to have_css("th[scope='col']", text: "Antworten")
      expect(block).to have_css("th[scope='col']", text: "Gut")
      online = block.find("tr", text: "Online")
      expect(online.all("td").map(&:text)).to eq ["20", "80 %", "20 %"]
    end

    it "marks a group below ten answers as a tendency, and only that one" do
      block = crosstabs_block(page)

      expect(block.find("tr", text: "Mitmachbox · Rathaus")).to have_text "Tendenz (unter 10 Antworten)"
      expect(block.find("tr", text: "Online")).not_to have_text "Tendenz"
    end

    it "shows no sentence when the platform names no largest difference" do
      expect(crosstabs_block(page)).not_to have_text "Größter Unterschied"
    end

    context "with a largest difference" do
      let(:crosstabs) do
        [table.merge("highlight" => {
          "option_id" => 111, "option_label" => "Gut",
          "high" => { "key" => "web", "label" => "Online", "count" => 16, "n" => 20, "percent" => 80 },
          "low" => { "key" => "loc:rathaus", "label" => "Rathaus", "count" => 10, "n" => 25, "percent" => 40 }
        })]
      end

      it "shows the sentence" do
        expect(crosstabs_block(page)).to have_text "Größter Unterschied: Gut, Online 80 % gegenüber Rathaus 40 %"
      end
    end

    context "with texts of the platform" do
      let(:crosstabs) do
        [table.merge(
          "question_prompt" => "<script>alert(1)</script>Frage", "by_label" => "<b>Merkmal</b>",
          "options" => [{ "id" => 111, "label" => "<i>Gut</i>" }, { "id" => 112, "label" => "Schlecht" }],
          "rows" => [{ "key" => "k", "label" => "<img src=x onerror=alert(1)>", "n" => 12, "counts" => [6, 6] }],
          "highlight" => { "option_label" => "<u>Gut</u>",
                           "high" => { "label" => "<s>A</s>", "percent" => 70 },
                           "low" => { "label" => "<s>B</s>", "percent" => 20 } }
        )]
      end

      it "escapes every one of them" do
        html = render_section.native.to_html

        expect(html).not_to include("<script>alert(1)</script>")
        expect(html).not_to include("<img src=x")
        expect(html).not_to include("<i>Gut</i>")
        expect(html).not_to include("<u>Gut</u>")
        expect(html).to include("&lt;img src=x onerror=alert(1)&gt;")
      end
    end

    it "reads a table without rows, options or counts tolerantly" do
      stats["report"]["crosstabs"] = [{ "question" => "k-place", "by" => "channel" },
                                      { "question" => "k-age", "by" => "k-place", "rows" => [{ "label" => "A", "n" => 12 }],
                                        "options" => [{ "label" => "X" }] }]

      block = crosstabs_block(render_section)

      expect(block.all("tbody tr").last.all("td").map(&:text)).to eq ["12", "0 %"]
    end
  end

  describe "in the public footer and the PDF" do
    [{}, { pdf_mode: true }, { admin_tools: true, pdf_mode: true }].each do |locals|
      it "shows the tables without any tool (#{locals.inspect})" do
        block = crosstabs_block(render_section(**locals))

        expect(block).to have_css("table")
        expect(block).not_to have_css("form")
        expect(block).not_to have_button "Lösen"
        expect(block).not_to have_text "Höchstens"
        expect(block).not_to have_text "aufgeteilt nach"
      end

      it "hides the block when no table is pinned (#{locals.inspect})" do
        stats["report"]["crosstabs"] = []

        expect(render_section(**locals)).not_to have_css("section[data-section='crosstabs']")
      end
    end
  end

  describe "in the admin view" do
    let(:extra) { { admin_tools: true } }
    let(:two_tables) do
      [table, table.merge("question" => "k-age", "by" => "k-place", "by_label" => "Wie gefällt Ihnen der Platz?")]
    end

    it "offers the picker with the choice questions, the place first, and the limit" do
      block = crosstabs_block(render_section)
      form = block.find("form[action='#{mitmachbox_crosstab_adm_projekts_phase_path(phase_id)}']")

      expect(form["data-turbo-frame"]).to eq "mitmachbox-crosstab-preview-#{phase_id}"
      expect(form).to have_css("label", text: "Frage")
      expect(form).to have_css("label", text: "aufgeteilt nach")
      expect(form).to have_button "Vorschau"
      expect(form.find("select[name='question']").all("option").map(&:text)).to eq ["Wie gefällt Ihnen der Platz?", "Wie alt sind Sie?"]
      expect(form.find("select[name='by']").all("option").map(&:text)).to eq ["Erhebungsort", "Wie alt sind Sie?", "Wie gefällt Ihnen der Platz?"]
      expect(form.find("input[name='return_to']", visible: :all)["value"]).to eq "/adm/projekts/phases/#{phase_id}/evaluation"
      expect(block).to have_text "Höchstens 12 Kreuztabellen können angeheftet werden."
      expect(block).to have_css("turbo-frame#mitmachbox-crosstab-preview-#{phase_id}")
    end

    it "carries the pairs shown now into the picker" do
      stats["report"]["crosstabs"] = two_tables
      form = crosstabs_block(render_section).find("form[method='get']")

      expect(form.all("input[name='pins[][question]']", visible: :all).map { |input| input["value"] }).to eq %w[k-place k-age]
      expect(form.all("input[name='pins[][by]']", visible: :all).map { |input| input["value"] }).to eq %w[channel k-place]
    end

    it "shows the picker even when no table is pinned yet" do
      stats["report"]["crosstabs"] = []

      block = crosstabs_block(render_section)

      expect(block).to have_button "Vorschau"
      expect(block).not_to have_css("table")
    end

    it "offers no picker for a survey without a question to start from" do
      stats["results"]["questions"] = [questions.last]
      stats["report"]["crosstabs"] = []

      expect(render_section).not_to have_css("section[data-section='crosstabs']")
    end

    it "offers no picker without answers" do
      stats["responses_total"] = 0
      stats["report"]["crosstabs"] = []

      expect(render_section).not_to have_css("section[data-section='crosstabs']")
    end

    it "offers no picker without a published version" do
      stats["published"] = false
      stats["report"]["crosstabs"] = []

      expect(render_section).not_to have_css("section[data-section='crosstabs']")
    end

    it "gives each table a button that sends the list without it" do
      stats["report"]["crosstabs"] = two_tables
      forms = crosstabs_block(render_section).all("form[method='post']")

      expect(forms.size).to eq 2
      first = forms.first
      expect(first["action"]).to eq mitmachbox_crosstab_pins_adm_projekts_phase_path(phase_id)
      expect(first).to have_button "Lösen"
      expect(first.find("input[name='_method']", visible: :all)["value"]).to eq "patch"
      expect(first.all("input[name='pins[][question]']", visible: :all).map { |input| input["value"] }).to eq %w[k-age]
      expect(first.all("input[name='pins[][by]']", visible: :all).map { |input| input["value"] }).to eq %w[k-place]
      expect(first.find("input[name='unpin']", visible: :all)["value"]).to eq "1"
      expect(forms.last.all("input[name='pins[][question]']", visible: :all).map { |input| input["value"] }).to eq %w[k-place]
    end

    it "sends an empty list for the last table" do
      form = crosstabs_block(render_section).find("form[method='post']")

      expect(form).to have_button "Lösen"
      expect(form).not_to have_css("input[name='pins[][question]']", visible: :all)
    end

    it "says that one pinned table no longer fits, and keeps the buttons of the others" do
      stats["report"]["crosstabs_removed"] = 1

      block = crosstabs_block(render_section)

      expect(block).to have_text "1 angeheftete Kreuztabelle passt nicht mehr zu den aktuellen Fragen und wird nicht angezeigt."
      expect(block).to have_button "Lösen"
    end

    it "says how many pinned tables no longer fit" do
      stats["report"]["crosstabs_removed"] = 2

      expect(crosstabs_block(render_section)).to have_text(
        "2 angeheftete Kreuztabellen passen nicht mehr zu den aktuellen Fragen und werden nicht angezeigt."
      )
    end

    it "says nothing about dropped tables when none was dropped" do
      block = crosstabs_block(render_section)

      expect(block).not_to have_text "passt nicht mehr"
      expect(block).not_to have_text "passen nicht mehr"
    end

    it "leaves the limit out when the report names none" do
      stats["report"].delete("max_pinned")

      expect(crosstabs_block(render_section)).not_to have_text "Höchstens"
    end
  end
end

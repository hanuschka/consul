require "rails_helper"

# The free-text block of the Mitmachbox section: the count and the word cloud
# of each question from the stored stats, and the live texts only for admins.
describe "adm/projekts/projekts/evaluation/mitmachbox/_open_responses", type: :view do
  let(:partial) { "adm/projekts/projekts/evaluation/mitmachbox_phase_section" }
  let(:phase_id) { 31 }
  let(:frame_path) { "/adm/projekts/phases/#{phase_id}/mitmachbox_open_answers?question_id=11" }

  let(:questions) do
    [
      { "id" => 11, "prompt" => "Was fehlt hier?", "question_type" => "open", "answered" => 40, "reached" => 40,
        "open_answer_count" => 25, "options" => [] },
      { "id" => 12, "prompt" => "Nur Ankreuzen", "question_type" => "single_choice", "answered" => 40, "reached" => 40,
        "open_answer_count" => 0, "options" => [] },
      { "id" => 13, "prompt" => "Noch wenig", "question_type" => "open", "answered" => 3, "reached" => 3,
        "open_answer_count" => 1, "options" => [] }
    ]
  end
  let(:words) { [{ "word" => "Bank", "count" => 8 }, { "word" => "Baum", "count" => 4 }, { "word" => "Licht", "count" => 1 }] }
  let(:wordclouds) do
    [{ "question_id" => 11, "wordcloud" => { "words" => words, "text_count" => 25, "german_only" => false, "too_few" => false } },
     { "question_id" => 13, "wordcloud" => { "words" => [], "text_count" => 1, "german_only" => false, "too_few" => true } }]
  end
  let(:stats) do
    { "linked" => true, "published" => true, "responses_total" => 40, "responses_device" => 30, "responses_web" => 10,
      "places_count" => 1, "days_count" => 3, "languages_count" => 1, "open_text_count" => 26,
      "results" => { "responses_total" => 40, "questions" => questions, "channels" => [], "languages" => [] },
      "report" => { "open_answer_wordclouds" => wordclouds } }
  end
  let(:phase) do
    { "phase_id" => phase_id, "phase_title" => "Marktplatz", "phase_type" => "ProjektPhase::MitmachboxPhase",
      "stats" => stats }
  end

  around { |example| I18n.with_locale(:de, &example) }

  def render_section(**locals)
    render partial: partial, locals: { phase: phase, accent_color: "#0E7490", accent_light_color: "#CFFAFE",
                                       accent_shades: ["#0E7490"] }.merge(locals)
    Capybara.string(rendered)
  end

  def block(page)
    page.find("[data-section='open_responses']")
  end

  it "lists each question with free texts, with the count, and skips the others" do
    section = block(render_section)

    expect(section).to have_css("h4", text: "Was fehlt hier?")
    expect(section).to have_css("h4", text: "Noch wenig")
    expect(section).not_to have_text "Nur Ankreuzen"
    expect(section).to have_text "25 Freitexte"
    expect(section).to have_text "1 Freitext"
    expect(section).to have_text "Freitexte", minimum: 1
  end

  it "has the PDF chunk of the block" do
    expect(render_section).to have_css("[data-pdf-chunk='phase:#{phase_id}:open_responses']")
  end

  it "shows the words in the platform's order with their size steps" do
    words = block(render_section).all(".adm-wordcloud__word")

    expect(words.map(&:text)).to eq %w[Bank Baum Licht]
    expect(words.map { |word| word[:class][/-size-\d/] }).to eq %w[-size-5 -size-3 -size-1]
  end

  it "escapes a word" do
    words[0] = { "word" => "<b>x</b>", "count" => 8 }

    html = render_section.native.to_html

    expect(html).not_to include("<b>x</b>")
    expect(html).to include("&lt;b&gt;x&lt;/b&gt;")
  end

  it "says the cloud is missing for too few texts" do
    expect(block(render_section)).to have_css(".phase-empty-note", text: "Die Wortwolke erscheint ab 20 deutschen Antworten.")
  end

  it "says the cloud comes from German answers only" do
    wordclouds[0]["wordcloud"]["german_only"] = true

    expect(block(render_section)).to have_css(".phase-empty-note", text: "Wortwolke nur aus deutschen Antworten.")
  end

  it "is not in the page without free texts" do
    stats["open_text_count"] = 0

    expect(render_section).not_to have_css("[data-section='open_responses']")
  end

  describe "in the admin view" do
    it "folds the texts of each question, loaded only when opened, with a label to show and to hide them" do
      page = render_section(admin_tools: true)
      fold = block(page).first("details.kern-accordion:not([open])", visible: :all)
      summary = fold.find("summary")
      frame = fold.find("turbo-frame#mitmachbox-open-answers-11", visible: :all)

      expect(summary.find(".-when-closed", visible: :all).text(:all)).to eq "Freitexte anzeigen"
      expect(summary.find(".-when-open", visible: :all).text(:all)).to eq "Freitexte ausblenden"
      expect(frame[:src]).to eq frame_path
      expect(frame[:loading]).to eq "lazy"
      expect(fold[:ontoggle]).to include("setAttribute('loading', 'eager')")
      expect(block(page)).to have_css("details.kern-accordion", count: 2, visible: :all)
      expect(block(page)).not_to have_css("a[data-turbo-frame]")
    end

    it "never reads the open answers while rendering" do
      expect_any_instance_of(Mitmachbox::Resources::OpenAnswers).not_to receive(:list)

      render_section(admin_tools: true)
    end
  end

  describe "in the public footer" do
    it "shows the count and the cloud, but no link, no frame and no call to the platform" do
      expect(Mitmachbox::Resources::OpenAnswers).not_to receive(:new)
      expect_any_instance_of(Mitmachbox::Resources::OpenAnswers).not_to receive(:list)

      page = render_section

      expect(block(page)).to have_text "25 Freitexte"
      expect(block(page)).to have_css(".adm-wordcloud__word", text: "Bank")
      expect(page).not_to have_css("turbo-frame")
      expect(page).not_to have_css("a[href*='mitmachbox_open_answers']")
      expect(page).not_to have_text "Freitexte anzeigen"
      expect(page).not_to have_text "Die Freitexte stehen im CSV-Export"
    end
  end

  describe "in the PDF" do
    it "has no frame and no link, even if admin tools are passed, and names the CSV export" do
      expect_any_instance_of(Mitmachbox::Resources::OpenAnswers).not_to receive(:list)

      page = render_section(pdf_mode: true, admin_tools: true)

      expect(page).not_to have_css("turbo-frame")
      expect(page).not_to have_css("a[href*='mitmachbox_open_answers']")
      expect(block(page)).to have_text "Die Freitexte stehen im CSV-Export der Phase.", count: 2
      expect(block(page)).to have_css(".adm-wordcloud__word", text: "Bank")
    end
  end

  describe "texts the API should not have sent" do
    it "never renders a text, a quote or a sample, in any of the three places" do
      wordclouds[0]["wordcloud"]["words"][0]["texts"] = ["GEHEIMER-FREITEXT"]
      wordclouds[0]["wordcloud"]["sample"] = ["GEHEIMER-FREITEXT"]
      stats["results"]["open_answers"] = [{ "question_id" => 11, "texts" => [{ "text" => "GEHEIMER-FREITEXT" }] }]
      stats["report"]["themes"] = [{ "label" => "Parken", "quotes" => ["GEHEIMES-ZITAT"] }]

      [{}, { admin_tools: true }, { pdf_mode: true, admin_tools: true }].each do |locals|
        html = render_section(**locals).native.to_html

        expect(html).not_to include("GEHEIMER-FREITEXT")
        expect(html).not_to include("GEHEIMES-ZITAT")
      end
    end
  end
end

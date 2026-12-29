require "rails_helper"

describe "Adm Mitmachbox test run", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:questions) do
    [
      { "id" => 1, "position" => 1, "prompt" => "Nutzen Sie die Bibliothek?",
        "question_type" => "single_choice", "required" => true,
        "options" => [
          { "id" => 11, "label" => "Ja", "position" => 1, "next_question_id" => 3, "ends_survey" => false },
          { "id" => 12, "label" => "Nein", "position" => 2, "next_question_id" => nil, "ends_survey" => true }
        ] },
      { "id" => 2, "position" => 2, "prompt" => "Wie oft?", "question_type" => "single_choice",
        "required" => false, "options" => [] },
      { "id" => 3, "position" => 3, "prompt" => "Wie zufrieden sind Sie?", "question_type" => "rating",
        "required" => false, "options" => [] }
    ]
  end
  let(:survey) do
    { "id" => 7, "title" => "Umfrage", "state" => "draft", "responses_count" => 0,
      "draft_version" => { "id" => 30, "version_number" => 1 }, "current_version" => nil,
      "current_version_id" => nil }
  end

  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys, find: survey) }
  let(:version_detail) { { "id" => 30, "questions" => questions } }
  let(:versions) { instance_double(Mitmachbox::Resources::Versions, find: version_detail) }
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys, versions: versions) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def test_run(**params)
    get mitmachbox_test_run_adm_projekts_phase_path(projekt_phase, version: "draft", **params)
    response.body
  end

  def t_run(key)
    I18n.t("adm.projekts.phases.mitmachbox_test_run.#{key}")
  end

  it "opens on the box's welcome screen and starts with the first question" do
    welcome = Capybara.string(test_run)

    expect(welcome).to have_button(t_run(:start))
    expect(welcome).to have_field("started", type: :hidden, with: "1")
    expect(welcome).not_to have_text("Nutzen Sie die Bibliothek?")
    expect(test_run(started: 1)).to include("Nutzen Sie die Bibliothek?")
  end

  it "runs a draft that has never been published" do
    expect(test_run(started: 1)).to include("Nutzen Sie die Bibliothek?")
    expect(versions).to have_received(:find).with(7, 30).at_least(:once)
  end

  it "counts the questions as the box does and leaves the total open while paths differ" do
    expect(test_run(started: 1)).to include(I18n.t("adm.projekts.phases.mitmachbox_test_run.step_open",
current: 1))
    expect(test_run(answered: 1, answers: { "1" => ["11"] }))
      .to include(I18n.t("adm.projekts.phases.mitmachbox_test_run.step", current: 2, total: 2))
  end

  it "follows a jump to its target" do
    body = test_run(answered: 1, answers: { "1" => ["11"] })

    expect(body).to include("Wie zufrieden sind Sie?")
    expect(body).not_to include("Wie oft?")
  end

  it "says on the box's closing screen that the test run saves nothing" do
    page = Capybara.string(test_run(answered: 1, answers: { "1" => ["12"] }))
    box = page.find("[data-controller~='adm--mitmachbox-box']")

    expect(box["data-adm--mitmachbox-box-thanks-note-value"]).to eq t_run(:nothing_saved)
    expect(I18n.t("adm.projekts.phases.mitmachbox_test_run.nothing_saved", locale: :de))
      .to eq "Im Probedurchlauf wird nichts gespeichert."
  end

  it "shows the closing screen for an answer that ends the survey" do
    expect(test_run(answered: 1, answers: { "1" => ["12"] })).to include(t_run(:finished))
  end

  it "keeps a required question until an answer is chosen" do
    body = test_run(answered: 1)

    expect(body).to include(t_run(:required))
    expect(body).to include("Nutzen Sie die Bibliothek?")
  end

  it "stores nothing, so results and participation stay unchanged" do
    expect do
      test_run(answered: 1, answers: { "1" => ["11"] })
      test_run(answered: 3, answers: { "1" => ["11"] })
    end.not_to change(MitmachboxParticipation, :count)

    expect(response.body).to include(t_run(:finished))
  end

  it "runs the published version on request" do
    survey.merge!("draft_version" => nil, "current_version" => { "id" => 29, "version_number" => 1 })

    get mitmachbox_test_run_adm_projekts_phase_path(projekt_phase, version: "current", started: 1)

    expect(versions).to have_received(:find).with(7, 29)
    expect(response.body).to include("Nutzen Sie die Bibliothek?")
  end

  it "is not available to a projekt manager who may not edit the phase" do
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, :moderate, projekt: projekt_phase.projekt, projekt_manager: manager)
    login_as(manager.user)

    get mitmachbox_test_run_adm_projekts_phase_path(projekt_phase, version: "draft")

    expect(response).to have_http_status(:redirect)
    expect(versions).not_to have_received(:find)
  end

  it "names what is tested without mentioning versions" do
    survey.merge!("current_version" => { "id" => 29, "version_number" => 3 })
    allow(versions).to receive(:find).with(7, 29).and_return("id" => 29, "questions" => questions)

    { "draft" => :version_draft, "current" => :version_current }.each do |version, key|
      get mitmachbox_test_run_adm_projekts_phase_path(projekt_phase, version: version, started: 1)
      frame = Capybara.string(response.body).find("turbo-frame#mitmachbox_test_run")

      expect(frame).to have_css("h3", text: t_run(key))
      expect(frame.text(:all)).not_to match(/Version|version/)
    end
  end

  it "says there are no questions without mentioning versions" do
    allow(versions).to receive(:find).and_return("id" => 30, "questions" => [])

    frame = Capybara.string(test_run).find("turbo-frame#mitmachbox_test_run")

    expect(frame).to have_text(t_run(:no_questions))
    expect(frame.text(:all)).not_to match(/Version|version/)
  end

  it "offers the test run on the questions tab as a dialog around a lazy frame" do
    get mitmachbox_questions_adm_projekts_phase_path(projekt_phase)

    frame = Capybara.string(response.body)
      .find("dialog[data-controller='mitmachbox-dialog'] turbo-frame#mitmachbox_test_run", visible: :all)

    expect(frame["src"]).to eq mitmachbox_test_run_adm_projekts_phase_path(projekt_phase, version: "draft")
    expect(frame["loading"]).to eq "lazy"
  end

  it "wraps the stepper in the frame the dialog loads" do
    page = Capybara.string(test_run(started: 1))

    expect(page).to have_css("turbo-frame#mitmachbox_test_run .adm-mitmachbox-box")
    expect(page).to have_css("turbo-frame#mitmachbox_test_run form")
  end

  it "keeps stepping inside the frame, so the browser URL stays on the questions tab" do
    page = Capybara.string(test_run(started: 1))

    expect(page).not_to have_css("turbo-frame#mitmachbox_test_run [data-turbo-action]")
  end

  it "links back to the questions tab" do
    page = Capybara.string(test_run)

    expect(page).to have_link(href: mitmachbox_questions_adm_projekts_phase_path(projekt_phase))
  end

  context "when the version has extra languages" do
    let(:tr_prompt) { "Kütüphaneyi kullanıyor musunuz?" }
    let(:translated_questions) do
      questions.deep_dup.tap do |list|
        list[0]["prompt_i18n"] = {
          "tr" => { "text" => tr_prompt, "state" => "current" },
          "uk" => { "text" => "Ви користуєтеся бібліотекою?", "state" => "stale" }
        }
        list[0]["options"][0]["label_i18n"] = {
          "tr" => { "text" => "Evet", "state" => "current" },
          "uk" => { "text" => "Так", "state" => "stale" }
        }
        list[0]["options"][1]["label_i18n"] = { "tr" => { "text" => "", "state" => "missing" } }
      end
    end
    let(:version_detail) do
      { "id" => 30, "questions" => translated_questions, "languages" => %w[tr uk],
        "language_names" => { "de" => "Deutsch", "tr" => "Türkisch", "uk" => "Ukrainisch" },
        "ui_texts" => { "tr" => { "next" => "Sonraki soru" }, "uk" => { "next" => "Наступне питання" } } }
    end

    def box_attribute(page, name)
      page.find("form[data-controller~='adm--mitmachbox-box']")["data-adm--mitmachbox-box-#{name}-value"]
    end

    def box_data(page, name)
      JSON.parse(box_attribute(page, name))
    end

    it "styles the language select as a KERN select" do
      page = Capybara.string(test_run(started: 1))

      expect(page).to have_css(".kern-form-input__select-wrapper " \
                               "select#mitmachbox-test-run-language.kern-form-input__select")
    end

    it "offers German and the version's languages in a select" do
      page = Capybara.string(test_run(started: 1))

      expect(page).to have_select(t_run(:language_label), options: %w[Deutsch Türkisch Ukrainisch], selected: "Deutsch")
    end

    it "hands the box its languages and screen texts" do
      page = Capybara.string(test_run(started: 1))

      expect(box_data(page, "languages")).to eq %w[de tr uk]
      expect(box_attribute(page, "language-names")).to be_nil
      expect(box_data(page, "ui-texts")).to eq(
        "tr" => { "next" => "Sonraki soru" }, "uk" => { "next" => "Наступне питання" }
      )
    end

    it "hands the box a current translation, and the German text where it is stale or missing" do
      question = box_data(Capybara.string(test_run(started: 1)), "question")

      expect(question["prompt"]).to eq "Nutzen Sie die Bibliothek?"
      expect(question["prompts"]).to eq(
        "de" => "Nutzen Sie die Bibliothek?", "tr" => tr_prompt, "uk" => "Nutzen Sie die Bibliothek?"
      )
      expect(question["options"].map { |option| option["labels"] }).to eq [
        { "de" => "Ja", "tr" => "Evet", "uk" => "Ja" },
        { "de" => "Nein", "tr" => "Nein", "uk" => "Nein" }
      ]
    end

    it "runs in the chosen language and keeps it from step to step" do
      page = Capybara.string(test_run(started: 1, lang: "tr"))

      expect(page).to have_select(t_run(:language_label), selected: "Türkisch")
      expect(box_attribute(page, "language")).to eq "tr"
      expect(page).to have_field("lang", type: :hidden, with: "tr")
      expect(page).to have_css("legend", text: tr_prompt)
      expect(page).to have_css("label", text: "1: Evet")
    end

    it "keeps the language on the welcome screen and when starting again" do
      expect(Capybara.string(test_run(lang: "uk"))).to have_field("lang", type: :hidden, with: "uk")

      finished = Capybara.string(test_run(answered: 1, answers: { "1" => ["12"] }, lang: "uk"))
      expect(finished).to have_link(href: /mitmachbox_test_run\?.*lang=uk/)
    end

    it "restarts at the first question when the language is changed" do
      page = Capybara.string(test_run(answered: 1, answers: { "1" => ["11"] }, lang: "tr"))
      change = page.find("form[data-controller='shared--auto-submit-form']")

      expect(change["action"]).to eq mitmachbox_test_run_adm_projekts_phase_path(projekt_phase)
      expect(change).to have_field("version", type: :hidden, with: "draft")
      expect(change).to have_field("started", type: :hidden, with: "1")
      expect(change).not_to have_field("answered", type: :hidden)
    end

    it "falls back to German for a language the version does not have" do
      page = Capybara.string(test_run(started: 1, lang: "xx"))

      expect(box_attribute(page, "language")).to eq "de"
      expect(page).to have_select(t_run(:language_label), selected: "Deutsch")
    end
  end

  it "offers no language select for a version in German only" do
    page = Capybara.string(test_run(started: 1))

    expect(page).not_to have_select(t_run(:language_label))
  end
end

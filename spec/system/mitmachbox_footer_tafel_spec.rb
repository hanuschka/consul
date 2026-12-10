require "rails_helper"

describe "The Tafel view of a Mitmachbox survey in the projekt footer", type: :system do
  let(:projekt) { create(:projekt) }
  let(:projekt_phase) { create(:mitmachbox_phase, projekt: projekt, active: true) }
  let(:survey) do
    {
      "state" => "open", "survey_id" => 7, "version_id" => 42, "title" => "Unsere Bücherei",
      "questions" => [
        { "id" => 1, "prompt" => "Nutzen Sie die Bücherei?", "question_type" => "single_choice",
          "required" => true,
          "options" => [{ "id" => 10, "label" => "Ja" }, { "id" => 11, "label" => "Nein" }] },
        { "id" => 2, "prompt" => "Was fehlt?", "question_type" => "multiple_choice", "required" => false,
          "options" => [{ "id" => 20, "label" => "Bücher" },
                        { "id" => 21, "label" => "Etwas anderes", "open_answer" => true }] }
      ]
    }
  end

  before do
    projekt_phase.settings.find_by!(key: "feature.general.answer_survey_online").update!(value: "active")
    allow(Mitmachbox::PublicSurveyService).to receive(:call).and_return(survey)
    allow(Mitmachbox::SubmitWebResponseService).to receive(:call).and_return("created")
    login_as(create(:user))
  end

  def phase_t(key, **options)
    I18n.t("custom.projekt_phases.mitmachbox_phase.#{key}", **options)
  end

  def visit_survey(**params)
    visit page_path(projekt.page.slug, projekt_phase_id: projekt_phase.id, **params)
  end

  def view_button(key)
    find(".js-mitmachbox-views .js-mitmachbox-view", text: phase_t(key))
  end

  def open_window
    within(".mitmachbox-scene--cta") { click_button phase_t("scene_open") }
    expect(page).to have_css("dialog.js-mitmachbox-window[open]")
  end

  def start
    press_key(6)
    expect(page).to have_css(".js-mitmachbox-survey-form.is-window:not(.is-welcome)")
  end

  def press_key(number)
    find(".js-mitmachbox-window .js-mitmachbox-key[data-key='#{number}']").click
  end

  def option_input(id)
    find("input[value='#{id}']", visible: :all)
  end

  def current_question
    find(".js-mitmachbox-question:not([hidden])", visible: :all)["data-question-id"]
  end

  # Visually hidden (element-invisible) still counts as visible for Capybara.
  def rendered_width(selector)
    rect(selector)["width"]
  end

  def rect(selector)
    page.evaluate_script(<<~JS)
      (function(box) {
        return { top: box.top, bottom: box.bottom, left: box.left, right: box.right,
                 width: box.width, height: box.height };
      })(document.querySelector("#{selector}").getBoundingClientRect())
    JS
  end

  def box_painted?(within)
    page.evaluate_script(<<~JS) == 255
      document.querySelector("#{within} canvas").getContext("2d").getImageData(20, 20, 1, 1).data[3]
    JS
  end

  def expect_box_painted(within = ".js-mitmachbox-tafel")
    page.document.synchronize do
      raise Capybara::ExpectationNotMet, "box not drawn" unless box_painted?(within)
    end
  end

  def active_element(property)
    page.evaluate_script("document.activeElement.#{property}")
  end

  context "on a wide screen" do
    before { visit_survey }

    it "starts on the board in the street, the switch in the head of the phase" do
      expect(view_button("view_tafel")["aria-pressed"]).to eq("true")
      expect(view_button("view_form")["aria-pressed"]).to eq("false")
      expect(page).to have_css(".phase-head .js-mitmachbox-views")
      expect(page).to have_css(".js-mitmachbox-survey-form.is-tafel")
      expect(page).to have_css(".mitmachbox-scene--cta", text: phase_t("scene_questions", count: 2))
      expect(page).not_to have_css(".js-mitmachbox-card")
      expect(page).not_to have_css("dialog.js-mitmachbox-window[open]")
      expect_box_painted
    end

    it "hangs the scene on the head of the phase" do
      head = rect(".phase-head")
      scene = rect(".js-mitmachbox-scene")

      expect(scene["top"]).to be_within(1).of(head["bottom"])
      expect(scene["width"]).to be > 900
    end

    it "shows the plain board with the projekt and the phase where the platform has no picture" do
      expect(page).to have_css(".js-mitmachbox-tafel-face:not(.-pictured)")
      expect(page).to have_css(".mitmachbox-tafel--title", text: projekt.title)
      expect(page).to have_css(".mitmachbox-tafel--sub", text: projekt_phase.title)
      expect(page).not_to have_css(".mitmachbox-tafel--picture")
    end

    it "opens the box large in a window on its welcome screen" do
      open_window

      within("dialog.js-mitmachbox-window") do
        expect(page).to have_css("h2", text: "Unsere Bücherei")
        expect(page).to have_button(phase_t("window_restart"))
        expect(page).to have_button(I18n.t("application.close"))
        expect(page).to have_css(".mitmachbox-window--hint kbd", text: "Enter")
      end
      expect(page).to have_css(".js-mitmachbox-survey-form.is-welcome")
      expect(active_element("getAttribute('aria-label')")).to eq(phase_t("window_start"))
      expect(rendered_width(".js-mitmachbox-window .adm-mitmachbox-box"))
        .to be > 1.8 * rendered_width(".js-mitmachbox-tafel .adm-mitmachbox-box")
      expect(rect(".js-mitmachbox-window")["bottom"]).to be <= page.evaluate_script("window.innerHeight")
      expect_box_painted(".js-mitmachbox-window")
    end

    it "keeps the whole window on screen in a low browser window" do
      page.driver.browser.manage.window.resize_to(1200, 560)
      open_window

      window = rect(".js-mitmachbox-window")

      expect(window["top"]).to be >= 0
      expect(window["bottom"]).to be <= page.evaluate_script("window.innerHeight")
    ensure
      page.driver.browser.manage.window.resize_to(1200, 800)
    end

    it "sizes the box so the screen shows the box's pixels one to one where there is room" do
      expect_box_painted

      crisp_width = lambda do |*args|
        page.evaluate_script("window.MitmachboxBoxScreen.crispWidth(#{args.join(", ")})")
      end
      screen_pixels = ->(box_width, ratio) { (box_width * 0.66885 * ratio).round }

      expect(screen_pixels.call(crisp_width.call(1400, 1000, 1), 1)).to eq(800)
      expect(screen_pixels.call(crisp_width.call(1100, 800, 1.25), 1.25)).to eq(800)
      expect(screen_pixels.call(crisp_width.call(2600, 1900, 1), 1)).to eq(1600)
      # Too small for one to one, or more than 15 % smaller to get there: as large as there is room.
      expect(crisp_width.call(763, 680, 1)).to be_within(0.5).of(763)
      expect(crisp_width.call(1400, 1000, 1.25)).to be_within(0.5).of(1000 * 244 / 189.0)
    end

    it "shows the window full screen and back" do
      open_window
      click_button phase_t("fullscreen")

      expect(page).to have_button(phase_t("fullscreen_exit"))
      expect(page.evaluate_script("document.fullscreenElement.className"))
        .to include("js-mitmachbox-window-frame")

      start
      press_key(1)
      expect(option_input(10)).to be_checked

      click_button phase_t("fullscreen_exit")

      expect(page).to have_button(phase_t("fullscreen"))
      expect(page.evaluate_script("document.fullscreenElement")).to be_nil
      expect(page).to have_css(".js-mitmachbox-window .js-mitmachbox-key.is-down[data-key='1']")
    end

    context "with the window open" do
      before { open_window }

      it "starts with key 6 and puts the question on the box" do
        start

        expect(find(".js-mitmachbox-next-key")["aria-label"]).to eq(phase_t("next_question"))
        expect(active_element("textContent.trim()")).to eq("Nutzen Sie die Bücherei?")
        expect(rendered_width(".js-mitmachbox-window .mitmachbox-survey-option")).to be <= 1
        expect(rendered_width(".js-mitmachbox-window .mitmachbox-survey-question-legend")).to be <= 1
      end

      it "answers with the keys and goes on with key 6" do
        start
        press_key(1)

        expect(option_input(10)).to be_checked
        expect(page).to have_css(".js-mitmachbox-key.is-down[data-key='1']")

        press_key(2)

        expect(option_input(11)).to be_checked
        expect(option_input(10)).not_to be_checked
        expect(page).to have_css(".js-mitmachbox-key.is-down", count: 1)

        press_key(6)

        expect(current_question).to eq("2")
        expect(page).not_to have_css(".js-mitmachbox-key.is-down")
      end

      it "answers with the number keys and Enter, as on app.mitmachboxen.de" do
        find("dialog.js-mitmachbox-window").send_keys(:enter)
        expect(page).to have_css(".js-mitmachbox-survey-form:not(.is-welcome)")

        find("dialog.js-mitmachbox-window").send_keys("2")
        expect(option_input(11)).to be_checked

        find("dialog.js-mitmachbox-window").send_keys("6")
        expect(current_question).to eq("2")
      end

      it "keeps a required question on screen and says so when key 6 is pressed without an answer" do
        start
        press_key(6)

        expect(page).to have_css(".js-mitmachbox-window .js-mitmachbox-error", text: phase_t("select_answer"))
        expect(current_question).to eq("1")
      end

      it "toggles several answers with the keys on a multiple choice question" do
        start
        press_key(1)
        press_key(6)
        press_key(1)
        press_key(2)

        expect(option_input(20)).to be_checked
        expect(option_input(21)).to be_checked

        press_key(1)

        expect(option_input(20)).not_to be_checked
      end

      it "shows the text field of an open answer under the box" do
        start
        press_key(1)
        press_key(6)

        expect(page).not_to have_field(phase_t("open_answer_label"))

        press_key(2)

        within(".js-mitmachbox-window") { fill_in phase_t("open_answer_label"), with: "Zeitschriften" }
        expect(page).to have_css("dialog.js-mitmachbox-window[open]")
      end

      it "sends the answers with key 6 on the last question" do
        start
        press_key(1)
        press_key(6)
        press_key(1)

        expect(find(".js-mitmachbox-next-key")["aria-label"]).to eq(phase_t("submit_button"))
        expect(Mitmachbox::SubmitWebResponseService).not_to have_received(:call)

        press_key(6)

        expect(page).to have_content(phase_t("thank_you"))
        expect(Mitmachbox::SubmitWebResponseService).to have_received(:call).with(
          hash_including(answers: [{ question_id: 1, option_id: 10 }, { question_id: 2, option_id: 20 }])
        )
      end

      it "starts over with every answer away" do
        start
        press_key(1)
        press_key(6)
        press_key(2)
        click_button phase_t("window_restart")

        expect(page).to have_css(".js-mitmachbox-survey-form.is-welcome")
        expect(current_question).to eq("1")
        expect(option_input(10)).not_to be_checked
        expect(option_input(21)).not_to be_checked
      end

      it "goes on where it was after the window was closed, the questions back in the card" do
        start
        press_key(2)
        click_button I18n.t("application.close")

        expect(page).not_to have_css("dialog.js-mitmachbox-window[open]")
        expect(page).to have_css(".js-mitmachbox-card .js-mitmachbox-fields", visible: :all)

        open_window

        expect(page).to have_css(".js-mitmachbox-survey-form:not(.is-welcome)")
        expect(page).to have_css(".js-mitmachbox-key.is-down[data-key='2']")
      end

      it "keeps the answers when switching to the form" do
        start
        press_key(2)
        click_button I18n.t("application.close")
        view_button("view_form").click

        expect(view_button("view_form")["aria-pressed"]).to eq("true")
        expect(page).to have_css(".js-mitmachbox-card")
        expect(rendered_width(".mitmachbox-survey-option")).to be > 100
        expect(option_input(11)).to be_checked
      end
    end

    context "in the form" do
      before { view_button("view_form").click }

      it "shows the question card with the board as a picture beside it" do
        card = rect(".js-mitmachbox-card")
        scene = rect(".js-mitmachbox-scene")

        expect(page).to have_css(".mitmachbox-survey-question-hint", text: phase_t("single_hint"))
        expect(scene["left"]).to be > card["right"]
        expect(page).not_to have_css(".mitmachbox-scene--cta")
        expect(page).to have_content(phase_t("still_note"))
      end

      it "leads to the box with the link beside the card" do
        click_button phase_t("still_link")

        expect(view_button("view_tafel")["aria-pressed"]).to eq("true")
        expect(page).to have_css(".mitmachbox-scene--cta")
      end
    end
  end

  context "with the form set as the phase's start view" do
    before do
      projekt_phase.settings.find_by!(key: ProjektPhase::MitmachboxPhase::START_VIEW_KEY)
                   .update!(value: "formular")
    end

    it "opens with the form and still offers the Tafel" do
      visit_survey

      expect(view_button("view_form")["aria-pressed"]).to eq("true")
      expect(rendered_width(".mitmachbox-survey-option")).to be > 100

      view_button("view_tafel").click

      expect(page).to have_css(".mitmachbox-scene--cta")
      expect_box_painted
    end

    it "opens with the Tafel for a link that asks for it" do
      visit_survey(mitmachbox_view: "tafel")

      expect(view_button("view_tafel")["aria-pressed"]).to eq("true")
      expect(page).to have_css(".mitmachbox-scene--cta")
    end
  end

  context "with a board made on the platform" do
    let(:tafel) do
      { "project_id" => 3, "version" => "2026-12-01T10:00:00Z",
        "layers" => [{ "name" => "tafel", "bleed" => true }], "geometry" => {}}
    end
    let(:picture_loads) do
      page.evaluate_async_script(<<~JS)
        var done = arguments[0];
        var probe = new Image();

        probe.onload = function() { done(true); };
        probe.onerror = function() { done(false); };
        probe.src = document.querySelector(".js-mitmachbox-tafel-face").dataset.picture;
      JS
    end

    before do
      allow(Mitmachbox::PublicTafelImage).to receive_messages(
        available_for?: true, call: Rails.root.join("spec/fixtures/files/clippy.jpg").binread
      )
      allow(Mitmachbox::PublicTafelService).to receive(:call).and_return(tafel)
    end

    it "lays the platform's picture of the board over the plain one" do
      visit_survey

      expect(picture_loads).to be true
      expect(page).to have_css(".js-mitmachbox-tafel-face.-pictured .mitmachbox-tafel--picture")
      expect(Mitmachbox::PublicTafelService).to have_received(:call).with(projekt_phase).at_least(:once)
    end

    it "shows the plain board when the platform has no picture after all" do
      allow(Mitmachbox::PublicTafelService).to receive(:call).and_return(nil)

      visit_survey

      expect(picture_loads).to be false
      expect(page).to have_css(".js-mitmachbox-tafel-face:not(.-pictured)")
      expect(page).to have_css(".mitmachbox-tafel--title", text: projekt.title)
    end
  end

  context "when the survey is not answered online" do
    before do
      projekt_phase.settings.find_by!(key: "feature.general.answer_survey_online").update!(value: "")
      visit_survey
    end

    it "shows the scene as a picture: the box on its board, nothing to press" do
      expect(page).to have_css(".mitmachbox-stage.-picture[data-screen='welcome'] .mitmachbox-scene")
      expect(page).to have_css(".mitmachbox-tafel--title", text: projekt.title)
      expect(page).not_to have_css(".js-mitmachbox-view")
      expect(page).not_to have_css(".mitmachbox-scene button")
      expect(page).not_to have_css(".js-mitmachbox-survey-form")
      expect_box_painted(".js-mitmachbox-scene-picture")
    end
  end

  context "when the visitor has answered already" do
    before do
      allow_any_instance_of(ProjektPhase::MitmachboxPhase).to receive(:answered_by?).and_return(true)
      visit_survey
    end

    it "says so in the scene, the box giving its thanks" do
      expect(page).to have_css(".mitmachbox-scene--note[role='status']", text: phase_t("already_answered"))
      expect(page).to have_css(".mitmachbox-stage.-picture[data-screen='thanks'] .mitmachbox-scene")
      expect(page).not_to have_css(".js-mitmachbox-survey-form")
      expect_box_painted(".js-mitmachbox-scene-picture")
    end
  end

  context "with an extra language" do
    before do
      survey["languages"] = %w[tr]
      survey["language_names"] = { "de" => "Deutsch", "tr" => "Türkçe" }
      survey["questions"][0]["prompt_i18n"] = { "tr" => { "text" => "Kütüphaneyi kullanıyor musunuz?",
                                                          "state" => "current" }}
      visit_survey
    end

    it "changes the language from the list in the head and keeps the chosen view" do
      expect(page).not_to have_button(phase_t("language_change"))

      view_button("view_form").click
      within(".phase-head") { select "Türkçe", from: phase_t("language_label") }

      expect(page).to have_css(".js-mitmachbox-question-prompt", text: "Kütüphaneyi kullanıyor musunuz?")
      expect(view_button("view_form")["aria-pressed"]).to eq("true")
      expect(page).to have_select(phase_t("language_label"), selected: "Türkçe")
    end
  end

  context "on a phone" do
    before do
      page.driver.browser.manage.window.resize_to(375, 800)
      visit_survey
    end

    after { page.driver.browser.manage.window.resize_to(1200, 800) }

    it "shows the board as a picture and answers in the form" do
      expect(view_button("view_tafel")["aria-pressed"]).to eq("true")
      expect(page).not_to have_css(".mitmachbox-scene--cta")
      expect(page).to have_content(phase_t("phone_note"))
      expect_box_painted

      board = rect(".js-mitmachbox-scene .mitmachbox-tafel")
      scene = rect(".js-mitmachbox-scene")

      expect(board["left"]).to be >= scene["left"]
      expect(board["right"]).to be <= scene["right"]

      within(".mitmachbox-stage--phone") { click_button phase_t("scene_open") }

      expect(view_button("view_form")["aria-pressed"]).to eq("true")
      expect(page).not_to have_css("dialog.js-mitmachbox-window[open]")
      expect(rendered_width(".mitmachbox-survey-option")).to be > 100
      expect(page).not_to have_css(".js-mitmachbox-scene")
    end
  end
end

require "rails_helper"

describe "The Tafel view of a Mitmachbox survey in the projekt footer", type: :system do
  let(:projekt) { create(:projekt) }
  let(:projekt_phase) { create(:mitmachbox_phase, projekt: projekt, active: true) }
  let(:survey) do
    {
      "state" => "open", "survey_id" => 7, "version_id" => 42,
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

  def phase_t(key)
    I18n.t("custom.projekt_phases.mitmachbox_phase.#{key}")
  end

  def visit_survey(**params)
    visit page_path(projekt.page.slug, projekt_phase_id: projekt_phase.id, **params)
  end

  def view_button(key)
    find(".js-mitmachbox-view", text: phase_t(key))
  end

  def press_key(number)
    find(".js-mitmachbox-key[data-key='#{number}']").click
  end

  def option_input(id)
    find("input[value='#{id}']", visible: :all)
  end

  def current_question
    find(".js-mitmachbox-question:not([hidden])", visible: :all)["data-question-id"]
  end

  # Visually hidden (element-invisible) still counts as visible for Capybara.
  def rendered_width(selector)
    page.evaluate_script("document.querySelector('#{selector}').getBoundingClientRect().width")
  end

  def box_painted?
    page.evaluate_script(<<~JS) == 255
      document.querySelector(".js-mitmachbox-tafel canvas").getContext("2d")
        .getImageData(20, 20, 1, 1).data[3]
    JS
  end

  def expect_box_painted
    page.document.synchronize { raise Capybara::ExpectationNotMet, "box not drawn" unless box_painted? }
  end

  context "on a wide screen" do
    before { visit_survey }

    it "starts on the drawn box, with the question kept for screen readers" do
      expect(view_button("view_tafel")["aria-pressed"]).to eq("true")
      expect(view_button("view_form")["aria-pressed"]).to eq("false")
      expect(page).to have_css(".js-mitmachbox-tafel canvas")
      expect(page).to have_css(".js-mitmachbox-survey-form.is-tafel")
      expect(rendered_width(".mitmachbox-survey-option")).to be <= 1
      expect(rendered_width(".mitmachbox-survey-question-legend")).to be <= 1
      expect(find(".js-mitmachbox-question-prompt", text: "Nutzen Sie die Bücherei?", visible: :all))
        .to be_present
      expect_box_painted
    end

    context "in a tall window" do
      before { page.driver.browser.manage.window.resize_to(1200, 1200) }
      after { page.driver.browser.manage.window.resize_to(1200, 800) }

      it "draws the box as wide as the survey column" do
        expect_box_painted

        expect(rendered_width(".js-mitmachbox-tafel .adm-mitmachbox-box"))
          .to be_within(1).of(rendered_width(".js-mitmachbox-survey-form"))
      end
    end

    it "keeps the whole box on screen in a low window" do
      expect_box_painted

      box_height = page.evaluate_script(
        "document.querySelector('.js-mitmachbox-tafel .adm-mitmachbox-box').getBoundingClientRect().height"
      )
      expect(box_height).to be < page.evaluate_script("window.innerHeight")
      expect(rendered_width(".js-mitmachbox-tafel .adm-mitmachbox-box"))
        .to be < rendered_width(".js-mitmachbox-survey-form")
    end

    it "sizes the box so the screen shows the box's pixels one to one where there is room" do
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

    it "shows the box full screen and back" do
      click_button phase_t("fullscreen")

      expect(page).to have_button(phase_t("fullscreen_exit"))
      expect(page.evaluate_script("document.fullscreenElement.className"))
        .to include("js-mitmachbox-survey-form")

      press_key(1)
      expect(option_input(10)).to be_checked

      click_button phase_t("fullscreen_exit")

      expect(page).to have_button(phase_t("fullscreen"))
      expect(page.evaluate_script("document.fullscreenElement")).to be_nil
    end

    it "answers with the keys and goes on with key 6" do
      press_key(1)

      expect(option_input(10)).to be_checked
      expect(page).to have_css(".js-mitmachbox-key.is-down[data-key='1']")

      press_key(2)

      expect(option_input(11)).to be_checked
      expect(option_input(10)).not_to be_checked
      expect(page).to have_css(".js-mitmachbox-key.is-down", count: 1)

      press_key(6)

      expect(page).to have_css(".js-mitmachbox-question[data-question-id='2']:not([hidden])", visible: :all)
      expect(page).not_to have_css(".js-mitmachbox-key.is-down")
    end

    it "keeps a required question on screen and says so when key 6 is pressed without an answer" do
      press_key(6)

      expect(page).to have_css(".js-mitmachbox-error", text: phase_t("select_answer"))
      expect(current_question).to eq("1")
    end

    it "toggles several answers with the keys on a multiple choice question" do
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
      press_key(1)
      press_key(6)

      expect(page).not_to have_field(phase_t("open_answer_label"))

      press_key(2)

      fill_in phase_t("open_answer_label"), with: "Zeitschriften"
      expect(page).to have_css(".js-mitmachbox-tafel")
    end

    it "leads to the submit button on the last question and saves only when it is pressed" do
      press_key(1)
      press_key(6)
      press_key(1)
      press_key(6)

      submit = find_button(phase_t("submit_button"))
      expect(page.evaluate_script("document.activeElement.value")).to eq(submit.value)
      expect(Mitmachbox::SubmitWebResponseService).not_to have_received(:call)

      submit.click

      expect(page).to have_content(phase_t("thank_you"))
      expect(Mitmachbox::SubmitWebResponseService).to have_received(:call).with(
        hash_including(answers: [{ question_id: 1, option_id: 10 }, { question_id: 2, option_id: 20 }])
      )
    end

    it "keeps the answers when switching to the form and back" do
      press_key(2)
      view_button("view_form").click

      expect(view_button("view_form")["aria-pressed"]).to eq("true")
      expect(page).not_to have_css(".js-mitmachbox-tafel")
      expect(rendered_width(".mitmachbox-survey-option")).to be > 100
      expect(option_input(11)).to be_checked

      view_button("view_tafel").click

      expect(page).to have_css(".js-mitmachbox-key.is-down[data-key='2']")
      expect(option_input(11)).to be_checked
    end
  end

  context "with an extra language" do
    before do
      survey["languages"] = %w[tr]
      survey["language_names"] = { "de" => "Deutsch", "tr" => "Türkçe" }
      survey["questions"][0]["prompt_i18n"] = { "tr" => { "text" => "Kütüphaneyi kullanıyor musunuz?",
                                                          "state" => "current" } }
      visit_survey
    end

    it "changes the language from the list and keeps the chosen view" do
      expect(page).not_to have_button(phase_t("language_change"))

      view_button("view_form").click
      select "Türkçe", from: phase_t("language_label")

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

    it "starts in the form and still offers the box" do
      expect(view_button("view_form")["aria-pressed"]).to eq("true")
      expect(page).not_to have_css(".js-mitmachbox-tafel")
      expect(rendered_width(".mitmachbox-survey-option")).to be > 100

      view_button("view_tafel").click

      expect(page).to have_css(".js-mitmachbox-tafel canvas")
      expect_box_painted
    end
  end
end

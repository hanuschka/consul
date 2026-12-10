require "rails_helper"

describe "Answering a Mitmachbox survey from the projekt footer", type: :request do
  let(:projekt) { create(:projekt) }
  let(:projekt_phase) do
    create(:mitmachbox_phase, projekt: projekt, active: true)
  end
  let(:user) { create(:user) }

  let(:survey) do
    {
      "state" => "open",
      "survey_id" => 7,
      "version_id" => 42,
      "questions" => [
        {
          "id" => 1, "prompt" => "Single", "question_type" => "single_choice", "required" => true,
          "options" => [{ "id" => 10, "label" => "A" }, { "id" => 11, "label" => "B" }]
        },
        {
          "id" => 2, "prompt" => "Multi", "question_type" => "multiple_choice", "required" => false,
          "options" => [{ "id" => 20, "label" => "X" }, { "id" => 21, "label" => "Y" }]
        }
      ]
    }
  end

  before do
    enable_online_answering
    allow(Mitmachbox::PublicSurveyService).to receive(:call).and_return(survey)
    allow(Mitmachbox::SubmitWebResponseService).to receive(:call).and_return("created")
  end

  def enable_online_answering(value = "active")
    projekt_phase.settings.find_by!(key: "feature.general.answer_survey_online").update!(value: value)
  end

  def submit(answers)
    post mitmachbox_response_projekt_phase_path(projekt_phase), params: { mitmachbox_answers: answers }
  end

  def flash_notice
    request.flash[:notice]
  end

  def flash_alert
    request.flash[:alert]
  end

  context "as a signed-in user" do
    before { login_as(user) }

    it "submits the selected options and thanks the participant" do
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call).with(
        projekt_phase: projekt_phase,
        user: user,
        survey_version_id: 42,
        answers: [
          { question_id: 1, option_id: 10 },
          { question_id: 2, option_id: 20 },
          { question_id: 2, option_id: 21 }
        ],
        access_code: nil,
        duplicate_protection: nil,
        language: "de",
        client_digest: a_string_matching(/\A\h{32}\z/)
      )

      submit("1" => "10", "2" => %w[20 21])

      expect(response).to redirect_to(
        page_path(projekt.page.slug, projekt_phase_id: projekt_phase.id, anchor: "projekt-footer")
      )
      expect(flash_notice).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.thank_you"))
    end

    it "sends a day digest of the participant's connection and browser for the duplicate check" do
      allow(Mitmachbox::WebDigest).to receive(:for).with("127.0.0.1", "Testbrowser/1.0").and_return("d" * 32)
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call)
        .with(hash_including(client_digest: "d" * 32))

      post mitmachbox_response_projekt_phase_path(projekt_phase),
           params: { mitmachbox_answers: { "1" => "10" } }, headers: { "User-Agent" => "Testbrowser/1.0" }
    end

    it "keeps only one option for a single_choice question" do
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call)
        .with(hash_including(answers: [{ question_id: 1, option_id: 10 }]))

      submit("1" => %w[10 11])
    end

    it "drops an option that does not belong to the question" do
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call)
        .with(hash_including(answers: [{ question_id: 1, option_id: 10 }]))

      submit("1" => "10", "2" => "999")
    end

    it "refuses a submission that skips a required question" do
      expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

      submit("2" => "20")

      expect(flash_alert).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.missing_required"))
    end

    it "ignores a malformed answers payload instead of erroring" do
      malformed = [%w[10], { "1" => { "nested" => "10" }}, "junk", { "1" => [{ "a" => "10" }] }]

      malformed.each do |payload|
        expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

        submit(payload)

        expect(response).to have_http_status(:found)
        expect(flash_alert).to be_present
      end
    end

    it "refuses an empty submission that skips a required question" do
      expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

      submit({})

      expect(flash_alert).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.missing_required"))
    end

    it "refuses an empty submission when nothing is required" do
      survey["questions"].each { |question| question["required"] = false }
      expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

      submit({})

      expect(flash_alert).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.no_answers"))
    end

    it "refuses a second submission for the same version" do
      MitmachboxParticipation.create!(projekt_phase: projekt_phase, user: user, survey_version_id: 42)
      expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

      submit("1" => "10")

      expect(flash_notice).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.already_answered"))
    end

    it "allows a submission again once a new version is published" do
      MitmachboxParticipation.create!(projekt_phase: projekt_phase, user: user, survey_version_id: 41)
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call)

      submit("1" => "10")
    end

    it "refuses a survey that is not open" do
      survey["state"] = "closed"
      expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

      submit("1" => "10")

      expect(flash_alert).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.closed"))
    end

    it "reports a failure without recording anything when the platform is unreachable" do
      allow(Mitmachbox::SubmitWebResponseService).to receive(:call).and_raise(Mitmachbox::Error, "boom")

      submit("1" => "10")

      expect(flash_alert).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.submit_failed"))
      expect(MitmachboxParticipation.count).to eq(0)
    end

    it "refuses a submission after the phase has ended" do
      projekt_phase.update!(end_date: 2.days.ago, start_date: 10.days.ago)
      expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

      submit("1" => "10")

      expect(flash_alert).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.closed"))
    end

    it "refuses a submission before the phase has started" do
      projekt_phase.update!(start_date: 3.days.from_now, end_date: 10.days.from_now)
      expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

      submit("1" => "10")

      expect(flash_alert).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.closed"))
    end

    it "renders the survey as a wizard, usable without JavaScript" do
      get page_path(projekt.page.slug, projekt_phase_id: projekt_phase.id)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("js-mitmachbox-survey-form")
      expect(response.body).to include(I18n.t("custom.projekt_phases.mitmachbox_phase.next_question"))
      expect(response.body).to include(I18n.t("custom.projekt_phases.mitmachbox_phase.submit_button"))
      expect(response.body).to include("Single")
      expect(response.body).to include("Multi")
    end

    context "with a branching survey" do
      before do
        survey["questions"][0]["options"][1]["ends_survey"] = true
        survey["questions"][1]["required"] = true
      end

      it "drops answers to a question the branch skipped" do
        expect(Mitmachbox::SubmitWebResponseService).to receive(:call)
          .with(hash_including(answers: [{ question_id: 1, option_id: 11 }]))

        submit("1" => "11", "2" => "20")

        expect(flash_notice).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.thank_you"))
      end

      it "does not demand a required question the run never reached" do
        expect(Mitmachbox::SubmitWebResponseService).to receive(:call)

        submit("1" => "11")

        expect(flash_notice).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.thank_you"))
      end

      it "still demands a required question the run does reach" do
        expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

        submit("1" => "10")

        expect(flash_alert).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.missing_required"))
      end
    end

    it "ignores the phase user_status, matching what a box in public space can check" do
      projekt_phase.update!(user_status: "verified")
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call)

      submit("1" => "10")

      expect(flash_notice).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.thank_you"))
    end
  end

  context "as someone who manages the projekt, before the phase has started" do
    let(:admin) { create(:administrator).user }

    before do
      projekt_phase.update!(start_date: 3.days.from_now, end_date: 10.days.from_now)
    end

    def preview_note(key)
      I18n.t("custom.projekt_phases.mitmachbox_phase.manager_preview.#{key}")
    end

    it "lets an admin submit" do
      login_as(admin)
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call)
        .with(hash_including(user: admin, survey_version_id: 42))

      submit("1" => "10")

      expect(flash_notice).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.thank_you"))
    end

    it "lets a projekt manager with the manage permission submit" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :manage, projekt: projekt, projekt_manager: manager)
      login_as(manager.user)
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call)

      submit("1" => "10")

      expect(flash_notice).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.thank_you"))
    end

    it "refuses a projekt manager without the manage permission" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, projekt: projekt, projekt_manager: manager)
      login_as(manager.user)
      expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

      submit("1" => "10")

      expect(flash_alert).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.closed"))
    end

    it "still refuses an admin while the survey is not open" do
      survey["state"] = "draft"
      login_as(admin)
      expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

      submit("1" => "10")

      expect(flash_alert).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.closed"))
    end

    it "shows an admin the survey with a preview note" do
      login_as(admin)

      get page_path(projekt.page.slug, projekt_phase_id: projekt_phase.id)

      expect(response.body).to include("js-mitmachbox-survey-form")
      expect(response.body).to include(CGI.escapeHTML(preview_note("submittable")))
      expect(response.body).not_to include(I18n.t("custom.projekt_phases.mitmachbox_phase.closed"))
    end

    it "shows an admin a draft survey with the submit button disabled" do
      survey["state"] = "draft"
      login_as(admin)

      get page_path(projekt.page.slug, projekt_phase_id: projekt_phase.id)

      expect(response.body).to include(CGI.escapeHTML(preview_note("not_submittable")))
      submit_button = Nokogiri::HTML(response.body).at_css(".js-mitmachbox-submit")
      expect(submit_button["disabled"]).to be_present
    end

    it "keeps showing a regular user the closed note" do
      login_as(user)

      get page_path(projekt.page.slug, projekt_phase_id: projekt_phase.id)

      expect(response.body).not_to include("js-mitmachbox-survey-form")
      expect(response.body).to include(I18n.t("custom.projekt_phases.mitmachbox_phase.closed"))
    end
  end

  context "guest participation" do
    it "lets a guest submit" do
      guest = create(:user, guest: true)
      login_as(guest)

      expect(Mitmachbox::SubmitWebResponseService).to receive(:call)
        .with(hash_including(user: guest, survey_version_id: 42))

      submit("1" => "10")

      expect(flash_notice).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.thank_you"))
    end

    it "mints a guest for an anonymous visitor and accepts the submission" do
      submitted_user = nil
      allow(Mitmachbox::SubmitWebResponseService).to receive(:call) do |**kwargs|
        submitted_user = kwargs[:user]
        "created"
      end

      expect { submit("1" => "10") }.to change { User.where(guest: true).count }.by(1)

      expect(submitted_user).to eq(User.where(guest: true).last)
      expect(flash_notice).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.thank_you"))
    end

    it "reuses an established guest session instead of minting another" do
      allow(Mitmachbox::SubmitWebResponseService).to receive(:call)
      submit("1" => "10")

      expect { submit("2" => "20") }.not_to change { User.where(guest: true).count }
    end
  end

  context "when online answering is switched off" do
    before { enable_online_answering("") }

    it "refuses the submission" do
      login_as(user)
      expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

      submit("1" => "10")

      expect(flash_alert).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.closed"))
    end
  end

  it "lets a signed-out visitor take part without any phase configuration" do
    expect(Mitmachbox::SubmitWebResponseService).to receive(:call)

    expect { submit("1" => "10") }.to change { User.where(guest: true).count }.by(1)

    expect(flash_notice).to eq(I18n.t("custom.projekt_phases.mitmachbox_phase.thank_you"))
  end

  def footer_page(**extra)
    get page_path(projekt.page.slug, projekt_phase_id: projekt_phase.id, **extra)
    Nokogiri::HTML(response.body)
  end

  def phase_t(key)
    I18n.t("custom.projekt_phases.mitmachbox_phase.#{key}")
  end

  context "with a free-text option" do
    before do
      survey["questions"][0]["options"] << { "id" => 12, "label" => "Etwas anderes", "open_answer" => true }
      login_as(user)
    end

    def submit_with_texts(answers, texts)
      post mitmachbox_response_projekt_phase_path(projekt_phase),
           params: { mitmachbox_answers: answers, mitmachbox_open_answers: texts }
    end

    it "sends the text with the open-answer option" do
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call)
        .with(hash_including(answers: [{ question_id: 1, option_id: 12, text: "Mehr Sitzplätze" }]))

      submit_with_texts({ "1" => "12" }, { "12" => "  Mehr Sitzplätze " })
    end

    it "cuts a text over 500 characters to 500" do
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call) do |**kwargs|
        expect(kwargs[:answers].first[:text]).to eq("a" * 500)
        "created"
      end

      submit_with_texts({ "1" => "12" }, { "12" => "a" * 600 })
    end

    it "drops a text on an option that takes none, and an empty one" do
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call)
        .with(hash_including(answers: [{ question_id: 1, option_id: 10 }]))

      submit_with_texts({ "1" => "10" }, { "10" => "Nicht erlaubt", "12" => "Nicht gewählt" })
    end

    it "sends no text key for an open-answer option chosen without text" do
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call)
        .with(hash_including(answers: [{ question_id: 1, option_id: 12 }]))

      submit_with_texts({ "1" => "12" }, { "12" => "   " })
    end

    it "renders a textarea limited to 500 characters under the open-answer option only" do
      page = footer_page

      textareas = page.css("textarea.js-mitmachbox-open-answer")
      expect(textareas.size).to eq(1)
      expect(textareas.first["name"]).to eq("mitmachbox_open_answers[12]")
      expect(textareas.first["maxlength"]).to eq("500")
      expect(textareas.first["data-option-id"]).to eq("12")
    end
  end

  context "when the platform refuses the answers or does not answer" do
    before do
      survey["questions"][0]["options"] << { "id" => 12, "label" => "Etwas anderes", "open_answer" => true }
      login_as(user)
    end

    def submit_with_texts(answers, texts)
      post mitmachbox_response_projekt_phase_path(projekt_phase),
           params: { mitmachbox_answers: answers, mitmachbox_open_answers: texts }
    end

    def expect_answers_kept
      follow_redirect!
      page = Nokogiri::HTML(response.body)
      expect(page.at_css("#mitmachbox_question_1_option_12")["checked"]).to be_present
      expect(page.at_css("#mitmachbox_question_2_option_21")["checked"]).to be_present
      expect(page.at_css("#mitmachbox_question_2_option_20")["checked"]).to be_nil
      expect(page.at_css("textarea[name='mitmachbox_open_answers[12]']").text.strip).to eq("Mehr Sitzplätze")
    end

    # Built lazily: the error classes share lib/mitmachbox/error.rb, which is
    # only autoloaded once Mitmachbox::Error is referenced.
    {
      "a timeout" => -> { Mitmachbox::ConnectionError.new("execution expired") },
      "a survey closed meanwhile (422)" => -> { Mitmachbox::ValidationError.new(http_status: 422) },
      "a platform error (500)" => -> { Mitmachbox::ApiError.new(http_status: 500) }
    }.each do |label, error|
      it "keeps the answers after #{label} and fetches the survey afresh" do
        allow(Mitmachbox::SubmitWebResponseService).to receive(:call).and_raise(error.call)
        expect(Mitmachbox::PublicSurveyService).to receive(:expire!).with(projekt_phase.mitmachbox_survey_id)

        submit_with_texts({ "1" => "12", "2" => "21" }, { "12" => "Mehr Sitzplätze" })

        expect(flash_alert).to eq(phase_t("submit_failed"))
        expect(MitmachboxParticipation.count).to eq(0)
        expect_answers_kept
      end
    end

    it "says the survey changed and keeps the answers when a new version was published meanwhile (409)" do
      allow(Mitmachbox::SubmitWebResponseService).to receive(:call)
        .and_raise(Mitmachbox::ConflictError.new(http_status: 409, api_code: "version_superseded"))

      submit_with_texts({ "1" => "12", "2" => "21" }, { "12" => "Mehr Sitzplätze" })

      expect(flash_alert).to eq(phase_t("survey_changed"))
      expect_answers_kept
    end

    it "keeps the answers when a required question is missing" do
      expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

      submit_with_texts({ "2" => "21" }, {})

      expect(flash_alert).to eq(phase_t("missing_required"))
      follow_redirect!
      page = Nokogiri::HTML(response.body)
      expect(page.at_css("#mitmachbox_question_2_option_21")["checked"]).to be_present
    end
  end

  context "with Teilnahmecodes" do
    before do
      survey["duplicate_protection"] = "codes"
      survey["questions"][0]["options"] << { "id" => 12, "label" => "Etwas anderes", "open_answer" => true }
      login_as(user)
    end

    def submit_with_code(answers, code, texts = {})
      post mitmachbox_response_projekt_phase_path(projekt_phase),
           params: { mitmachbox_answers: answers, mitmachbox_open_answers: texts, access_code: code }
    end

    it "renders the code field" do
      expect(footer_page.at_css("input[name='access_code']")).to be_present
    end

    it "asks for the code without calling the platform" do
      expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

      submit_with_code({ "1" => "10" }, " ")

      expect(flash_alert).to eq(phase_t("access_code_required"))
    end

    it "passes the code on without spaces" do
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call)
        .with(hash_including(access_code: "12345123"))

      submit_with_code({ "1" => "10" }, "1234 5123")

      expect(flash_notice).to eq(phase_t("thank_you"))
    end

    %w[access_code_invalid access_code_used].each do |code|
      it "keeps the answers when the platform answers #{code}" do
        allow(Mitmachbox::SubmitWebResponseService).to receive(:call)
          .and_raise(Mitmachbox::ValidationError.new(http_status: 422, api_code: code))

        submit_with_code({ "1" => "12", "2" => %w[20 21] }, "11111111", { "12" => "Mehr Sitzplätze" })

        expect(flash_alert).to eq(phase_t("access_code_invalid"))
        expect(MitmachboxParticipation.count).to eq(0)

        follow_redirect!
        page = Nokogiri::HTML(response.body)
        expect(page.at_css("#mitmachbox_question_1_option_12")["checked"]).to be_present
        expect(page.at_css("#mitmachbox_question_1_option_10")["checked"]).to be_nil
        expect(page.at_css("#mitmachbox_question_2_option_20")["checked"]).to be_present
        expect(page.at_css("#mitmachbox_question_2_option_21")["checked"]).to be_present
        expect(page.at_css("textarea[name='mitmachbox_open_answers[12]']").text.strip).to eq("Mehr Sitzplätze")
      end
    end

    context "when the platform answers the code with a duplicate" do
      let(:cache) { ActiveSupport::Cache::MemoryStore.new }
      let(:responses) { instance_double(Mitmachbox::Resources::Responses) }

      before do
        allow(Rails).to receive(:cache).and_return(cache)
        allow(Mitmachbox::SubmitWebResponseService).to receive(:call).and_call_original
        allow(Mitmachbox::Client).to receive(:new).with(anonymous: true)
          .and_return(instance_double(Mitmachbox::Client, responses: responses))
        allow(responses).to receive(:create).and_return("status" => "duplicate", "id" => 9)
      end

      it "refuses the code instead of thanking, keeps the answers and records nothing" do
        submit_with_code({ "1" => "10" }, "12345123")

        expect(flash_notice).to be_nil
        expect(flash_alert).to eq(phase_t("access_code_invalid"))
        expect(MitmachboxParticipation.count).to eq(0)
        follow_redirect!
        page = Nokogiri::HTML(response.body)
        expect(page.at_css("#mitmachbox_question_1_option_10")["checked"]).to be_present
      end

      it "counts it as a failed code" do
        10.times { submit_with_code({ "1" => "10" }, "12345123") }

        submit_with_code({ "1" => "10" }, "12345123")

        expect(responses).to have_received(:create).exactly(10).times
        expect(flash_alert).to eq(phase_t("access_code_throttled"))
      end
    end

    it "tells a participant who already answered so, without spending the code again" do
      MitmachboxParticipation.create!(projekt_phase: projekt_phase, user: user, survey_version_id: 42)
      expect(Mitmachbox::SubmitWebResponseService).not_to receive(:call)

      submit_with_code({ "1" => "10" }, "12345123")

      expect(flash_notice).to eq(phase_t("already_answered"))
    end

    context "when someone keeps guessing codes" do
      let(:cache) { ActiveSupport::Cache::MemoryStore.new }
      let(:too_many) { phase_t("access_code_throttled") }

      before do
        allow(Rails).to receive(:cache).and_return(cache)
        allow(Mitmachbox::SubmitWebResponseService).to receive(:call)
          .and_raise(Mitmachbox::ValidationError.new(http_status: 422, api_code: "access_code_invalid"))
      end

      def guess(remote_addr: "127.0.0.1")
        post mitmachbox_response_projekt_phase_path(projekt_phase),
             params: { mitmachbox_answers: { "1" => "10" }, access_code: "11111111" },
             env: { "REMOTE_ADDR" => remote_addr }
      end

      def fail_ten_times(**args)
        10.times { guess(**args) }
        expect(Mitmachbox::SubmitWebResponseService).to have_received(:call).exactly(10).times
      end

      it "refuses the eleventh attempt without calling the platform and keeps the answers" do
        fail_ten_times

        guess

        expect(Mitmachbox::SubmitWebResponseService).to have_received(:call).exactly(10).times
        expect(flash_alert).to eq(too_many)
        follow_redirect!
        page = Nokogiri::HTML(response.body)
        expect(page.at_css("#mitmachbox_question_1_option_10")["checked"]).to be_present
      end

      it "lets another session on the same IP go on after ten failures" do
        fail_ten_times

        reset!
        guess

        expect(Mitmachbox::SubmitWebResponseService).to have_received(:call).exactly(11).times
        expect(flash_alert).to eq(phase_t("access_code_invalid"))
      end

      it "blocks the IP after fifty failures, across sessions" do
        5.times do
          reset!
          10.times { guess }
        end
        expect(Mitmachbox::SubmitWebResponseService).to have_received(:call).exactly(50).times

        reset!
        guess

        expect(Mitmachbox::SubmitWebResponseService).to have_received(:call).exactly(50).times
        expect(flash_alert).to eq(too_many)
      end

      it "counts failures per session, across IPs" do
        fail_ten_times

        guess(remote_addr: "10.0.0.2")

        expect(Mitmachbox::SubmitWebResponseService).to have_received(:call).exactly(10).times
        expect(flash_alert).to eq(too_many)
      end

      it "lets the visitor try again after ten minutes" do
        fail_ten_times

        travel_to(11.minutes.from_now) { guess }

        expect(Mitmachbox::SubmitWebResponseService).to have_received(:call).exactly(11).times
      end

      it "keeps the IP blocked for an hour" do
        5.times do
          reset!
          10.times { guess }
        end

        reset!
        travel_to(30.minutes.from_now) { guess }
        expect(Mitmachbox::SubmitWebResponseService).to have_received(:call).exactly(50).times
        expect(flash_alert).to eq(too_many)

        reset!
        travel_to(61.minutes.from_now) { guess }
        expect(Mitmachbox::SubmitWebResponseService).to have_received(:call).exactly(51).times
      end

      it "does not count a missing code as a failure" do
        11.times do
          post mitmachbox_response_projekt_phase_path(projekt_phase),
               params: { mitmachbox_answers: { "1" => "10" }, access_code: "" }
        end

        guess

        expect(Mitmachbox::SubmitWebResponseService).to have_received(:call).once
      end
    end

    it "never overflows the session cookie with kept free text" do
      survey["questions"][1]["options"] << { "id" => 22, "label" => "Sonstiges", "open_answer" => true }
      allow(Mitmachbox::SubmitWebResponseService).to receive(:call)
        .and_raise(Mitmachbox::ValidationError.new(http_status: 422, api_code: "access_code_invalid"))

      expect do
        submit_with_code({ "1" => "12", "2" => %w[20 22] }, "11111111",
                         { "12" => "&<>\"" * 125, "22" => "&" * 500 })
      end.not_to raise_error

      expect(response).to have_http_status(:found)
      expect(flash_alert).to eq(phase_t("access_code_invalid"))
      follow_redirect!
      page = Nokogiri::HTML(response.body)
      expect(page.at_css("#mitmachbox_question_1_option_12")["checked"]).to be_present
      expect(page.at_css("#mitmachbox_question_2_option_22")["checked"]).to be_present
    end

    it "keeps a short text next to one too long for the cookie" do
      allow(Mitmachbox::SubmitWebResponseService).to receive(:call)
        .and_raise(Mitmachbox::ValidationError.new(http_status: 422, api_code: "access_code_invalid"))
      survey["questions"][1]["options"] << { "id" => 22, "label" => "Sonstiges", "open_answer" => true }

      submit_with_code({ "1" => "12", "2" => "22" }, "11111111", { "12" => "&" * 500, "22" => "Bänke" })

      follow_redirect!
      page = Nokogiri::HTML(response.body)
      expect(page.at_css("textarea[name='mitmachbox_open_answers[12]']").text.strip).to eq("")
      expect(page.at_css("textarea[name='mitmachbox_open_answers[22]']").text.strip).to eq("Bänke")
    end

    it "also keeps the answers when the code is missing" do
      submit_with_code({ "1" => "10" }, "")

      follow_redirect!
      page = Nokogiri::HTML(response.body)
      expect(page.at_css("#mitmachbox_question_1_option_10")["checked"]).to be_present
    end
  end

  it "shows no code field and no hint under open protection" do
    survey["duplicate_protection"] = "open"

    page = footer_page

    expect(page.at_css("input[name='access_code']")).to be_nil
    expect(page.at_css(".js-mitmachbox-confirmation-hint")).to be_nil
  end

  context "with confirmation as duplicate protection" do
    before { survey["duplicate_protection"] = "confirmation" }

    def set_level(level)
      projekt_phase.settings
                   .find_by!(key: ProjektPhase::MitmachboxPhase::CONFIRMATION_LEVEL_KEY)
                   .update!(value: level)
    end

    def hint
      footer_page.at_css(".js-mitmachbox-confirmation-hint")
    end

    it "tells an unverified user in verified mode to verify, with a link" do
      set_level("verified")
      login_as(user)

      note = hint
      expect(note.text).to include(phase_t("confirmation_hint.verify"))
      expect(note.at_css("a[href='#{verification_path}']")).to be_present
    end

    it "accepts the answer of an unverified user in verified mode, unconfirmed" do
      set_level("verified")
      login_as(user)
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call)

      submit("1" => "10")

      expect(flash_notice).to eq(phase_t("thank_you"))
    end

    it "shows a verified user no hint" do
      set_level("verified")
      login_as(create(:user, :verified))

      expect(hint).to be_nil
    end

    it "shows a registered user in registered mode no hint" do
      login_as(user)

      expect(hint).to be_nil
    end

    it "asks an anonymous visitor to sign in, with a link" do
      note = hint

      expect(note.text).to include(phase_t("confirmation_hint.sign_in"))
      expect(note.at_css("a[href='#{new_user_session_path}']").text).to eq(phase_t("sign_in_link"))
    end

    # A guest is signed in already: the sign-in page would only send it back.
    it "asks a guest to sign in, without the link" do
      login_as(create(:user, guest: true))

      expect(hint.text).to include(phase_t("confirmation_hint.sign_in"))
      expect(hint.at_css("a[href='#{new_user_session_path}']")).to be_nil
    end
  end

  it "uses the German copy verbatim" do
    I18n.with_locale(:de) do
      expect(phase_t("access_code_required")).to eq("Bitte geben Sie Ihren Teilnahmecode ein.")
      expect(phase_t("access_code_invalid")).to eq("Dieser Teilnahmecode ist ungültig oder wurde schon verwendet.")
      expect(phase_t("access_code_throttled"))
        .to eq("Zu viele falsche Teilnahmecodes. Bitte versuchen Sie es in einigen Minuten erneut.")
      expect(phase_t("confirmation_hint.verify")).to eq("Ihre Antwort zählt erst, wenn Ihr Konto verifiziert ist.")
      expect(phase_t("confirmation_hint.sign_in")).to eq("Melden Sie sich an, damit Ihre Antwort gezählt wird.")
    end
  end

  context "when a signed-in citizen answers a survey moved into a foreign project" do
    let(:responses) { instance_double(Mitmachbox::Resources::Responses) }

    before do
      survey["duplicate_protection"] = "confirmation"
      allow(Mitmachbox::SubmitWebResponseService).to receive(:call).and_call_original
      allow(Mitmachbox::Client).to receive(:new).with(anonymous: true)
        .and_return(instance_double(Mitmachbox::Client, responses: responses))
      login_as(user)
    end

    it "retries without the confirmation and thanks the participant" do
      expect(responses).to receive(:create)
        .with(projekt_phase.mitmachbox_survey_id, hash_including(confirmation: "consul_account")).ordered
        .and_raise(Mitmachbox::ForbiddenError.new(http_status: 403, api_code: "foreign_project"))
      expect(responses).to receive(:create)
        .with(projekt_phase.mitmachbox_survey_id, hash_including(confirmation: nil)).ordered
        .and_return("status" => "created")

      submit("1" => "10")

      expect(flash_notice).to eq(phase_t("thank_you"))
      expect(MitmachboxParticipation.where(user: user).count).to eq(1)
    end

    it "says so when the platform does not count the answer sent without the confirmation" do
      allow(responses).to receive(:create)
        .with(projekt_phase.mitmachbox_survey_id, hash_including(confirmation: "consul_account"))
        .and_raise(Mitmachbox::ForbiddenError.new(http_status: 403, api_code: "foreign_project"))
      allow(responses).to receive(:create)
        .with(projekt_phase.mitmachbox_survey_id, hash_including(confirmation: nil))
        .and_return("status" => "created", "counted" => false)

      submit("1" => "10")

      expect(flash_notice).to eq(phase_t("thank_you_not_counted"))
      expect(MitmachboxParticipation.where(user: user).count).to eq(1)
    end

    it "sends no confirmation at all on an open survey" do
      survey["duplicate_protection"] = "open"
      expect(responses).to receive(:create).once
        .with(projekt_phase.mitmachbox_survey_id, hash_including(confirmation: nil)).and_return("status" => "created")

      submit("1" => "10")

      expect(flash_notice).to eq(phase_t("thank_you"))
    end
  end

  context "with questions in random order" do
    before do
      survey["questions"] = [
        { "id" => 1, "position" => 1, "prompt" => "Eins", "question_type" => "single_choice",
          "random_options" => true,
          "options" => [{ "id" => 10, "position" => 1, "label" => "A" },
                        { "id" => 11, "position" => 2, "label" => "B" },
                        { "id" => 12, "position" => 3, "label" => "C" },
                        { "id" => 13, "position" => 4, "label" => "Eigene", "open_answer" => true }] },
        { "id" => 2, "position" => 2, "prompt" => "Zwei", "question_type" => "single_choice",
          "random_position" => true, "options" => [{ "id" => 20, "position" => 1, "label" => "X" }] },
        { "id" => 3, "position" => 3, "prompt" => "Drei", "question_type" => "single_choice",
          "random_position" => true, "options" => [{ "id" => 30, "position" => 1, "label" => "Y" }] },
        { "id" => 4, "position" => 4, "prompt" => "Vier", "question_type" => "single_choice",
          "random_position" => true, "options" => [{ "id" => 40, "position" => 1, "label" => "Z" }] }
      ]
      allow(Mitmachbox::VisitOrder).to receive(:new_seed).and_return(12345)
      login_as(user)
    end

    it "renders the order the server path assumes, for a fixed seed" do
      expected = Mitmachbox::VisitOrder.call(survey["questions"], 12345)
      expected_ids = expected.map { |question| question["id"] }
      expect(expected_ids).not_to eq([1, 2, 3, 4])

      page = footer_page
      rendered_ids = page.css(".js-mitmachbox-question").map { |node| node["data-question-id"].to_i }
      rendered_options = page.css("[data-question-id='1'] input[type=radio]").map { |node| node["value"].to_i }
      expect(rendered_ids).to eq(expected_ids)
      expect(rendered_options).to eq(expected.first["options"].map { |option| option["id"] })
      expect(rendered_options.last).to eq(13)

      walked = nil
      allow(Mitmachbox::SurveyPath).to receive(:new).and_wrap_original do |original, questions|
        walked = questions.sort_by { |question| question["position"] }.map { |question| question["id"] }
        original.call(questions)
      end

      submit("1" => "10", "2" => "20", "3" => "30", "4" => "40")

      expect(walked).to eq(rendered_ids)
      expect(flash_notice).to eq(phase_t("thank_you"))
    end
  end

  context "with the Tafel view" do
    before { login_as(user) }

    def tafel(page)
      page.at_css(".js-mitmachbox-tafel")
    end

    it "offers the drawn box and the form as two views, shown by the script" do
      page = footer_page

      views = page.at_css(".js-mitmachbox-views")
      expect(views["hidden"]).not_to be_nil
      expect(views["role"]).to eq("group")
      expect(views["aria-label"]).to eq(phase_t("view_label"))
      expect(views.css("button.js-mitmachbox-view").map { |button| [button["data-view"], button.text.strip] })
        .to eq([["tafel", phase_t("view_tafel")], ["formular", phase_t("view_form")]])
      expect(views.css("button").map { |button| button["type"] }).to eq(%w[button button])
    end

    it "puts the scene inside the form, hidden until the script starts it" do
      page = footer_page

      expect(page.at_css(".js-mitmachbox-survey-form .js-mitmachbox-tafel")).to be_present
      expect(tafel(page)["hidden"]).not_to be_nil
      expect(tafel(page)["data-fonts-url"]).to end_with(".json")
      expect(tafel(page).at_css("canvas.adm-mitmachbox-box__screen")["aria-hidden"]).to eq("true")
      expect(tafel(page).css("button.js-mitmachbox-window-open").size).to eq(2)
      expect(tafel(page).css(".js-mitmachbox-key")).to be_empty
      expect(page.at_css("script[type=module][src*='mitmachbox_public']")).to be_present
    end

    it "draws the box to answer on in a window of the form" do
      window = footer_page.at_css(".js-mitmachbox-survey-form dialog.js-mitmachbox-window.js-dt-window")
      keys = window.css("button.js-mitmachbox-key")

      expect(window.at_css("##{window["aria-labelledby"]}")).to be_present
      expect(keys.map { |key| key["data-key"] }).to eq(%w[1 2 3 4 5 6])
      expect(keys.first(5).map { |key| [key["tabindex"], key["aria-hidden"]] }.uniq).to eq([["-1", "true"]])
      expect(keys.last["tabindex"]).to be_nil
      expect(keys.last["aria-label"]).to eq(phase_t("window_start"))
      expect(window.at_css("button.js-mitmachbox-restart").text.strip).to eq(phase_t("window_restart"))
    end

    it "offers a full-screen button, shown by the script where the browser can do it" do
      button = footer_page.at_css(".js-mitmachbox-window button.js-mitmachbox-fullscreen")

      expect(button["type"]).to eq("button")
      expect(button["hidden"]).not_to be_nil
      expect(button.text.strip).to eq(phase_t("fullscreen"))
      expect(button["data-label-exit"]).to eq(phase_t("fullscreen_exit"))
    end

    it "hands the box German and no screen texts for a survey without translations" do
      page = footer_page

      expect(tafel(page)["data-language"]).to eq("de")
      expect(JSON.parse(tafel(page)["data-ui-texts"])).to eq({})
    end

    it "hands the box the form language and the platform's screen texts" do
      survey["languages"] = %w[tr]
      survey["ui_texts"] = { "tr" => { "next" => "İleri" } }

      page = footer_page(mitmachbox_lang: "tr")

      expect(tafel(page)["data-language"]).to eq("tr")
      expect(JSON.parse(tafel(page)["data-ui-texts"])).to eq("tr" => { "next" => "İleri" })
    end

    it "offers no Tafel when a question has more options than the box has keys" do
      survey["questions"][1]["options"] = (1..6).map { |n| { "id" => 100 + n, "label" => "Option #{n}" } }

      page = footer_page

      expect(page.at_css(".js-mitmachbox-views")).to be_nil
      expect(tafel(page)).to be_nil
      expect(page.at_css("script[src*='mitmachbox_public']")).to be_nil
    end

    it "offers the Tafel for five options" do
      survey["questions"][1]["options"] = (1..5).map { |n| { "id" => 100 + n, "label" => "Option #{n}" } }

      expect(tafel(footer_page)).to be_present
    end
  end

  context "in the survey's languages" do
    let(:tr_prompt) { { "text" => "Kütüphaneyi kullanıyor musunuz?", "by" => "edit", "state" => "current" } }

    before do
      survey["languages"] = %w[tr en ls]
      survey["language_names"] = { "de" => "Deutsch", "tr" => "Türkçe", "en" => "English",
                                   "ls" => "Leichte Sprache" }
      survey["machine_notes"] = { "tr" => "Makine çevirisi", "en" => "Machine translated", "ls" => "" }
      survey["questions"][0]["prompt_i18n"] = {
        "tr" => tr_prompt,
        "en" => { "text" => "Old English", "by" => "edit", "state" => "stale" }
      }
      survey["questions"][0]["options"][0]["label_i18n"] = {
        "tr" => { "text" => "Evet", "by" => "edit", "state" => "current" }
      }
      login_as(user)
    end

    def language_form(page)
      page.at_css("form.mitmachbox-survey-languages")
    end

    def language_options(page)
      page.css(".mitmachbox-survey-languages select[name='mitmachbox_lang'] option")
    end

    def current_language(page)
      language_options(page).select { |option| option["selected"] }.map { |option| option.text.strip }
    end

    def machine_note(page)
      page.at_css(".js-mitmachbox-machine-note")
    end

    it "shows no language row when the survey has no extra languages" do
      survey.delete("languages")

      page = footer_page

      expect(page.at_css(".mitmachbox-survey-languages")).to be_nil
      expect(page.at_css("input[name='language']")["value"]).to eq("de")
      expect(machine_note(page)).to be_nil
    end

    it "shows a labelled list of the languages with the current one selected" do
      page = footer_page(mitmachbox_lang: "tr")

      expect(language_options(page).map { |option| option.text.strip })
        .to eq(["Deutsch", "Türkçe", "English", "Leichte Sprache"])
      expect(language_options(page).map { |option| option["value"] }).to eq(%w[de tr en ls])
      expect(current_language(page)).to eq(["Türkçe"])
      select_id = language_form(page).at_css("select")["id"]
      expect(language_form(page).at_css("label[for='#{select_id}']").text.strip)
        .to eq(phase_t("language_label"))
    end

    it "switches the language on the same page and phase, keeping the anchor, also without JavaScript" do
      form = language_form(footer_page(mitmachbox_lang: "tr"))

      expect(form["method"]).to eq("get")
      expect(form["action"]).to eq(page_path(projekt.page.slug, anchor: "projekt-footer"))
      expect(form.at_css("input[type=hidden][name='projekt_phase_id']")["value"]).to eq(projekt_phase.id.to_s)
      expect(form.at_css("button[type=submit]").text.strip).to eq(phase_t("language_change"))
    end

    it "keeps the chosen view when switching the language" do
      expect(language_form(footer_page).at_css("input[name='mitmachbox_view']")["value"]).to be_blank
      expect(language_form(footer_page(mitmachbox_view: "formular"))
               .at_css("input[name='mitmachbox_view']")["value"]).to eq("formular")
      expect(language_form(footer_page(mitmachbox_view: "<b>"))
               .at_css("input[name='mitmachbox_view']")["value"]).to be_blank
    end

    it "starts with the Consul language when the survey has it" do
      page = footer_page

      expect(current_language(page)).to eq(["English"])
      expect(page.at_css("input[name='language']")["value"]).to eq("en")
    end

    it "renders the Turkish prompt, labels and machine note" do
      page = footer_page(mitmachbox_lang: "tr")

      expect(page.at_css(".js-mitmachbox-question-prompt").text.strip).to eq("Kütüphaneyi kullanıyor musunuz?")
      expect(page.at_css("label[for='mitmachbox_question_1_option_10']").text.strip).to eq("Evet")
      expect(page.at_css("label[for='mitmachbox_question_1_option_11']").text.strip).to eq("B")
      expect(page.css(".js-mitmachbox-question-prompt").last.text.strip).to eq("Multi")
      expect(machine_note(page).text.strip).to eq("Makine çevirisi")
      expect(page.at_css("input[name='language']")["value"]).to eq("tr")
    end

    it "marks the language of the language names and of every translated text, not of German fallbacks" do
      page = footer_page(mitmachbox_lang: "tr")

      expect(language_options(page).map { |option| option["lang"] }).to eq(%w[de tr en de])
      expect(page.at_css(".js-mitmachbox-question-prompt")["lang"]).to eq("tr")
      expect(page.at_css("label[for='mitmachbox_question_1_option_10']")["lang"]).to eq("tr")
      expect(page.at_css("label[for='mitmachbox_question_1_option_11']")["lang"]).to be_nil
      expect(page.css(".js-mitmachbox-question-prompt").last["lang"]).to be_nil
    end

    it "marks a Leichte Sprache text as German and leaves German texts unmarked" do
      survey["questions"][0]["prompt_i18n"]["ls"] = { "text" => "Gehen Sie in die Bücherei?", "state" => "current" }

      expect(footer_page(mitmachbox_lang: "ls").at_css(".js-mitmachbox-question-prompt")["lang"]).to eq("de")
      expect(footer_page(mitmachbox_lang: "de").at_css(".js-mitmachbox-question-prompt")["lang"]).to be_nil
    end

    it "shows German for a stale translation" do
      page = footer_page(mitmachbox_lang: "en")

      expect(page.at_css(".js-mitmachbox-question-prompt").text.strip).to eq("Single")
    end

    it "falls back to the generic machine note when the platform sent none" do
      survey["machine_notes"].delete("tr")

      expect(machine_note(footer_page(mitmachbox_lang: "tr")).text.strip).to eq(phase_t("machine_note"))
    end

    it "shows no machine note in Leichte Sprache or German" do
      expect(machine_note(footer_page(mitmachbox_lang: "ls"))).to be_nil
      expect(machine_note(footer_page(mitmachbox_lang: "de"))).to be_nil
    end

    it "shows the Consul language for a language the survey does not have" do
      page = footer_page(mitmachbox_lang: "xx")

      expect(current_language(page)).to eq(["English"])
      expect(page.at_css("input[name='language']")["value"]).to eq("en")
    end

    it "sends the language the form was shown in" do
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call).with(hash_including(language: "tr"))

      post mitmachbox_response_projekt_phase_path(projekt_phase),
           params: { mitmachbox_answers: { "1" => "10" }, language: "tr" }

      expect(flash_notice).to eq(phase_t("thank_you"))
    end

    it "sends the language it resolves, never the raw parameter" do
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call).with(hash_including(language: "en"))

      post mitmachbox_response_projekt_phase_path(projekt_phase),
           params: { mitmachbox_answers: { "1" => "10" }, language: "xx" }
    end

    it "sends German for an unknown language when the Consul language is not in the survey" do
      survey["languages"] = %w[tr]
      expect(Mitmachbox::SubmitWebResponseService).to receive(:call).with(hash_including(language: "de"))

      post mitmachbox_response_projekt_phase_path(projekt_phase),
           params: { mitmachbox_answers: { "1" => "10" }, language: "xx" }
    end

    it "keeps the language on the way back after a refused code" do
      survey["duplicate_protection"] = "codes"
      allow(Mitmachbox::SubmitWebResponseService).to receive(:call)
        .and_raise(Mitmachbox::ValidationError.new(http_status: 422, api_code: "access_code_invalid"))

      post mitmachbox_response_projekt_phase_path(projekt_phase),
           params: { mitmachbox_answers: { "1" => "10" }, access_code: "11111111", language: "tr" }

      expect(response).to redirect_to(
        page_path(projekt.page.slug, projekt_phase_id: projekt_phase.id, mitmachbox_lang: "tr",
                  anchor: "projekt-footer")
      )
    end

    it "keeps the language on every other way back to the form" do
      post mitmachbox_response_projekt_phase_path(projekt_phase), params: { mitmachbox_answers: {}, language: "tr" }

      expect(flash_alert).to eq(phase_t("missing_required"))
      expect(response.location).to include("mitmachbox_lang=tr")
    end

    it "keeps the language on the thank-you redirect" do
      post mitmachbox_response_projekt_phase_path(projekt_phase),
           params: { mitmachbox_answers: { "1" => "10" }, language: "tr" }

      expect(response.location).to include("mitmachbox_lang=tr")
    end

    it "deals the random order independently of the language" do
      survey["questions"] = [
        { "id" => 1, "position" => 1, "prompt" => "Eins", "question_type" => "single_choice",
          "random_options" => true,
          "options" => [{ "id" => 10, "position" => 1, "label" => "A" },
                        { "id" => 11, "position" => 2, "label" => "B" },
                        { "id" => 12, "position" => 3, "label" => "C" }] },
        { "id" => 2, "position" => 2, "prompt" => "Zwei", "question_type" => "single_choice",
          "random_position" => true, "options" => [{ "id" => 20, "position" => 1, "label" => "X" }] },
        { "id" => 3, "position" => 3, "prompt" => "Drei", "question_type" => "single_choice",
          "random_position" => true, "options" => [{ "id" => 30, "position" => 1, "label" => "Y" }] },
        { "id" => 4, "position" => 4, "prompt" => "Vier", "question_type" => "single_choice",
          "random_position" => true, "options" => [{ "id" => 40, "position" => 1, "label" => "Z" }] }
      ]
      allow(Mitmachbox::VisitOrder).to receive(:new_seed).and_return(12345)

      orders = %w[de tr en].map do |lang|
        page = footer_page(mitmachbox_lang: lang)
        [page.css(".js-mitmachbox-question").map { |node| node["data-question-id"].to_i },
         page.css("[data-question-id='1'] input[type=radio]").map { |node| node["value"].to_i }]
      end

      expect(orders.uniq.size).to eq(1)
      expect(orders.first.first).not_to eq([1, 2, 3, 4])
    end

    context "with the box's texts of the language" do
      before do
        survey["ui_texts"] = {
          "tr" => { "progress" => "Soru %d / %d", "progress_open" => "Soru %d", "next" => "Sonraki soru",
                    "last" => "Bitir", "required" => "Lütfen bir cevap seçin" }
        }
      end

      it "steps through the form with them" do
        page = footer_page(mitmachbox_lang: "tr")

        label = page.at_css(".js-mitmachbox-progress-label")
        expect(label["data-template"]).to eq("Soru {current} / {total}")
        expect(label["data-template-open"]).to eq("Soru {current}")
        expect(label["lang"]).to eq("tr")
        expect(page.at_css(".js-mitmachbox-next").text.strip).to eq("Sonraki soru")
        expect(page.at_css(".js-mitmachbox-next")["lang"]).to eq("tr")
        expect(page.at_css(".js-mitmachbox-submit")["value"]).to eq("Bitir")
        expect(page.at_css(".js-mitmachbox-error")["data-message"]).to eq("Lütfen bir cevap seçin")
      end

      it "keeps the form's own texts in German and where the language lacks one" do
        survey["ui_texts"]["tr"].delete("next")

        german = footer_page
        turkish = footer_page(mitmachbox_lang: "tr")

        expect(german.at_css(".js-mitmachbox-progress-label")["data-template"]).to eq(phase_t("progress"))
        expect(german.at_css(".js-mitmachbox-submit")["value"]).to eq(phase_t("submit_button"))
        expect(german.at_css(".js-mitmachbox-next")["lang"]).to be_nil
        expect(turkish.at_css(".js-mitmachbox-next").text.strip).to eq(phase_t("next_question"))
        expect(turkish.at_css(".js-mitmachbox-next")["lang"]).to be_nil
      end
    end
  end

  describe "the answers in the log" do
    it "filters the free texts and the access code, nested like the form sends them" do
      filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

      filtered = filter.filter("mitmachbox_answers" => { "11" => "21" },
                               "mitmachbox_open_answers" => { "31" => "Mein Name ist Erika" },
                               "access_code" => "4711 0815")

      expect(filtered["mitmachbox_open_answers"]).to eq "[FILTERED]"
      expect(filtered["access_code"]).to eq "[FILTERED]"
      expect(filtered["mitmachbox_answers"]).to eq("11" => "21")
    end
  end
end

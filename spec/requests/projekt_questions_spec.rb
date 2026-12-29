require "rails_helper"

# The Kurzumfrage of a phase in the new design (galerie/kurzumfrage, 08.12.2026): one
# question as a sheet, all questions as rows in one card.
describe "The questions of a Kurzumfrage", type: :request do
  let(:author) { create(:user) }
  let(:user) { create(:user) }
  let(:projekt) { create(:projekt) }
  let(:phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::QuestionPhase", active: true,
                                   start_date: 1.day.ago, end_date: Date.new(2099, 2, 28))
  end
  let(:path) { page_path(projekt.page.slug, projekt_phase_id: phase.id) }

  # The texts of the Kurzumfrage in the language of the test run.
  def text(key, **options)
    I18n.t("custom.projekts.projekt_questions.#{key}", **options)
  end

  def question(title, options: %w[Gut Schlecht], **attributes)
    ProjektQuestion.create!(projekt_phase: phase, author: author, title: title, **attributes).tap do |question|
      options.each { |value| ProjektQuestionOption.create!(question: question, value: value) }
    end
  end

  def vote(question, value, voter = create(:user))
    option = question.question_options.find { |o| o.value == value }
    ProjektQuestionAnswer.create!(question: question, question_option: option, user: voter)
  end

  def sheet
    get path

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body).find(".dt-quiz")
  end

  describe "one question" do
    let!(:first) { question("Wie gefällt Ihnen der Platz?") }

    it "shows the answers as rows and says what the question allows" do
      login_as(user)

      expect(sheet).to have_css("h3.dt-quiz--title", exact_text: "Wie gefällt Ihnen der Platz?")
      expect(sheet).to have_css(".dt-quiz--hint", text: text(:one_answer_until, date: I18n.l(Date.new(2099, 2, 28), format: :date_only)))
      expect(sheet).to have_css("label.dt-quiz--row", count: 2)
      expect(sheet).to have_css("label.dt-quiz--row input[type=radio]:not([disabled])", count: 2, visible: :all)
      expect(sheet).to have_css(".dt-quiz--state", exact_text: "")
      expect(sheet).not_to have_css(".dt-quiz--gate")
      expect(sheet).not_to have_css(".dt-quiz--step")
      expect(sheet).not_to have_css(".dt-quiz--nav")
    end

    it "marks the own answer" do
      login_as(user)
      vote(first, "Gut", user)

      expect(sheet).to have_css("label.dt-quiz--row.-active .dt-quiz--label", exact_text: "Gut")
      expect(sheet).to have_css(".dt-quiz--state", text: text(:answered))
    end

    it "tells a visitor what is in the way and locks the answers" do
      sign_in = "/users/sign_in?projekt_phase_id=#{phase.id}"
      expect(sheet).to have_css(".dt-quiz--gate a.js-auth-window[href='#{sign_in}']")
      expect(sheet).to have_css("label.dt-quiz--row.-locked input[disabled]", count: 2, visible: :all)
      expect(sheet).to have_css(".dt-quiz--hint > span:first-child", exact_text: text(:one_answer))
      expect(sheet).not_to have_css(".callout")
    end
  end

  describe "the distribution of the answers" do
    let!(:first) { question("Wie gefällt Ihnen der Platz?", show_answers_count: true) }

    before do
      3.times { vote(first, "Gut") }
      vote(first, "Schlecht")
    end

    it "stays hidden until the citizen has answered" do
      login_as(user)

      expect(sheet).not_to have_css(".dt-quiz--fill")
      expect(sheet).not_to have_css(".dt-quiz--number")
      expect(sheet).not_to have_css(".dt-quiz--total")
    end

    it "shows as a bar in each row after the own answer" do
      login_as(user)
      vote(first, "Schlecht", user)

      expect(sheet).to have_css("label.dt-quiz--row", text: "Gut")
      expect(sheet).to have_css("label.dt-quiz--row .dt-quiz--fill[style='width: 60%']")
      expect(sheet).to have_css("label.dt-quiz--row.-active .dt-quiz--fill[style='width: 40%']")
      expect(sheet).to have_css(".dt-quiz--number", text: text(:votes, count: 3))
      expect(sheet).to have_css(".dt-quiz--total", exact_text: text(:votes_total, count: 5))
    end

    it "shows to everybody once the phase is over" do
      phase.update!(end_date: 1.day.ago)

      expect(sheet).to have_css(".dt-quiz--fill", count: 2)
      expect(sheet).to have_css(".dt-quiz--total", exact_text: text(:votes_total, count: 4))
    end

    it "never shows where the question keeps its numbers to itself" do
      first.update!(show_answers_count: false)
      login_as(user)
      vote(first, "Gut", user)

      expect(sheet).not_to have_css(".dt-quiz--fill")
      expect(sheet).not_to have_css(".dt-quiz--total")
    end
  end

  describe "several questions" do
    let!(:first) { question("Erste Frage?") }
    let!(:second) { question("Zweite Frage?") }
    let!(:third) { question("Dritte Frage?") }

    it "says where the citizen stands and leads on" do
      expect(sheet).to have_css(".dt-quiz--step-label", exact_text: text(:step, number: 1, total: 3))
      expect(sheet).to have_css(".dt-quiz--step-bar span[style='width: 33%']")
      expect(sheet).to have_link(text(:next_question), href: projekt_projekt_question_path(projekt, second, format: :js))
      expect(sheet).not_to have_link(text(:previous_question))
      expect(sheet).not_to have_link(text(:all_questions))
    end

    it "offers back and next in the middle and only back at the end" do
      get projekt_projekt_question_path(projekt, second, format: :js), xhr: true

      expect(response.body).to include(text(:step, number: 2, total: 3), text(:previous_question), text(:next_question))

      get projekt_projekt_question_path(projekt, third, format: :js), xhr: true

      expect(response.body).to include(text(:step, number: 3, total: 3), text(:previous_question))
      expect(response.body).not_to include(text(:next_question))
      expect(response.body).not_to include(I18n.t("legislation.questions.show.first_question"))
    end

    context "with the list of all questions switched on" do
      before { phase.settings.find_by!(key: "feature.general.show_questions_list").update!(value: "active") }

      def list
        get path

        expect(response).to have_http_status(:ok)

        Capybara.string(response.body).find("ol.dt-quiz-list")
      end

      it "starts with one row per question and what each has collected" do
        second.update!(show_answers_count: true, comments_enabled: true)
        third.update!(show_answers_count: false)
        first.update!(show_answers_count: false, comments_enabled: false)
        vote(second, "Gut")
        create(:comment, commentable: second)

        rows = list.all("li > a.dt-quiz-list--row")

        expect(rows.map { |row| row.find("strong").text }).to eq ["Erste Frage?", "Zweite Frage?", "Dritte Frage?"]
        expect(rows[1]).to have_css(".dt-quiz-list--text > span", exact_text: "#{text(:votes, count: 1)} · #{text(:open_answers, count: 1)}")
        expect(rows[0]).not_to have_css(".dt-quiz-list--text > span")
        expect(rows[1][:href]).to eq projekt_projekt_question_path(projekt, second, format: :js)
        expect(list).not_to have_css(".dt-quiz-list--state")
      end

      it "tells who is signed in which questions are answered" do
        login_as(user)
        vote(second, "Gut", user)

        rows = list.all("li > a.dt-quiz-list--row")

        expect(rows[0]).to have_css(".dt-quiz-list--state", text: text(:state_open))
        expect(rows[1]).to have_css(".dt-quiz-list--state", text: text(:answered))
        expect(rows[1][:class]).to include("-done")
        expect(rows[0][:class]).not_to include("-done")
      end

      it "leads from a question back to the list" do
        get projekt_projekt_question_path(projekt, second, format: :js), xhr: true

        expect(response.body).to include(text(:all_questions), "current_projekt_question_id=#{second.id}")
      end

      it "answers the way back with the rows of the list" do
        get projekt_projekt_questions_path(projekt, current_projekt_question_id: second.id, format: :js), xhr: true

        expect(response.body).to include("dt-quiz-list--row")
        expect(response.body).not_to include("projekt-question-list--item")
      end
    end
  end

  describe "the comments of a question" do
    let!(:first) { question("Was fehlt Ihnen?", comments_enabled: true) }

    it "are titled as open answers" do
      create(:comment, commentable: first, body: "Mehr Schatten")

      expect(sheet).to have_css(".dt-quiz--comments .dt-comments--title", text: text(:comments_title))
      expect(sheet).not_to have_css(".dt-comments--title", text: I18n.t("custom.shared.new_comments_component.comments"))
      expect(sheet).to have_css(".dt-quiz--comments .dt-comment--text", text: "Mehr Schatten")
    end

    it "asks for an answer and says when there is none yet" do
      login_as(user)

      expect(sheet).to have_css(".dt-quiz--comments .dt-comments--empty", exact_text: text(:comments_empty))
      expect(sheet).to have_css(".dt-quiz--comments textarea[placeholder='#{text(:comments_placeholder)}']")
      expect(sheet).not_to have_css(".dt-comments--empty", text: I18n.t("custom.shared.comment_sheet.empty"))
    end

    it "leave the title of every other comment block as it is" do
      Setting["process.ideas"] = true
      Setting["ideas.enable_comments"] = true
      idea = create(:idea, :accepted)
      create(:comment, commentable: idea)

      get idea_path(idea)

      expect(Capybara.string(response.body)).to have_css(".dt-comments--title",
                                                         text: I18n.t("custom.shared.new_comments_component.comments"))
    end
  end

  describe "saving an answer" do
    let!(:first) { question("Wie gefällt Ihnen der Platz?") }

    it "answers with the question, says that it is saved and keeps the focus on the answer" do
      login_as(user)

      post projekt_projekt_question_answers_path(projekt),
           params: { projekt_question_answer: { projekt_question_option_id: first.question_options.first.id } }, xhr: true

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("dt-quiz--row js-projekt-answer-option -active")
      expect(response.body).to include("saved-text", ".js-projekt-answer-form input:checked")
      expect(response.body).not_to include(".js-projekt-question-title\").trigger")
    end

    it "moves the focus to the question after turning the page" do
      get projekt_projekt_question_path(projekt, first, format: :js), xhr: true

      expect(response.body).to include(".js-projekt-question-title\").trigger(\"focus\")")
    end
  end

  # The old design stays as it was: its component, partials and styles are untouched, the
  # sheet lives beside them.
  describe "the old design" do
    let!(:first) { question("Erste Frage?") }
    let!(:second) { question("Zweite Frage?") }

    before { allow(Setting).to receive(:new_design_enabled?).and_return(false) }

    it "keeps the old markup of a question" do
      get projekt_projekt_question_path(projekt, first, format: :js), xhr: true

      expect(response.body).to include("projekt-question-answer-option", "projekt-question-section--quiz-question")
      expect(response.body).not_to include("dt-quiz", ".js-projekt-question-title")
    end

    it "keeps the old list of all questions" do
      get projekt_projekt_questions_path(projekt, current_projekt_question_id: first.id, format: :js), xhr: true

      expect(response.body).to include("projekt-question-list--item")
      expect(response.body).not_to include("dt-quiz-list")
    end

    it "keeps the old markup after an answer" do
      login_as(user)

      post projekt_projekt_question_answers_path(projekt),
           params: { projekt_question_answer: { projekt_question_option_id: first.question_options.first.id } }, xhr: true

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("projekt-question-answer-option -active")
      expect(response.body).not_to include("dt-quiz", "saved-text")
    end
  end
end

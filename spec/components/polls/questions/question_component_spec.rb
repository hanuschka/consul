require "rails_helper"

describe Polls::Questions::QuestionComponent do
  let(:poll) { create(:poll) }

  # The stylesheet gives the top padding to .poll-question--title only, so a
  # heading written into the intro must not carry that class.
  it "marks only the question title as title, not a heading in the intro" do
    question = create(:poll_question, poll: poll, title: "Which department?",
                                      intro: "<h3>Inventory</h3><p>Some context.</p>")

    render_inline Polls::Questions::QuestionComponent.new(question: question)

    expect(page).to have_css "h3.poll-question--title", text: "Which department?"
    expect(page).to have_css ".poll-question--intro h3", text: "Inventory"
    expect(page).not_to have_css ".poll-question--intro .poll-question--title"
    expect(page).to have_css "h3.poll-question--title", count: 1
  end

  describe "matrix question" do
    def matrix(answers: %w[Innenstadt Ortsteil Online Umland Nirgends], vote_type: "multiple",
               max_votes: 2, mandatory: true)
      votation_type = VotationType.new(vote_type: :matrix, max_votes: max_votes)
      question = create(:poll_question, :matrix, poll: poll, title: "Where do you shop?",
                                                 votation_type: votation_type)
      Polls::MatrixBuilder.new(question, rows: "Lebensmittel\nKleidung\nElektronik", answers: answers,
                                         vote_type: vote_type, max_votes: max_votes,
                                         mandatory: mandatory).call
      question.reload
    end

    def render_question(question)
      render_inline Polls::Questions::QuestionComponent.new(question: question)
    end

    it "draws the rows as one table with the answers as columns" do
      question = matrix

      render_question(question)

      expect(page).to have_css ".dt-matrix.js-poll-matrix[data-max='2']"
      expect(page).not_to have_css ".dt-matrix.-stacked"
      expect(page).to have_css ".dt-matrix[style*='--dt-matrix-columns: 5']"
      expect(page).to have_css ".dt-matrix--head[aria-hidden='true'] .dt-matrix--column", count: 5
      expect(page.all(".dt-matrix--head .dt-matrix--column").first).to have_text "Innenstadt"
      expect(page).to have_css ".dt-matrix > .poll-question--nested-question.dt-matrix--row", count: 3
      expect(page).to have_css ".dt-matrix--row [role='group'][aria-labelledby$='_title'] .poll-answer-group",
                               count: 15
      expect(page).to have_css ".dt-matrix--row .js-matrix-toggle[aria-expanded='true']", count: 3

      row_id = "poll_question_row_#{question.rows.first.id}"
      expect(page).to have_css "##{row_id}_answers[aria-labelledby='#{row_id}_title']"
      expect(page).not_to have_css "#poll_question_#{question.id}_answers"
    end

    it "keeps one line for screen readers to hear that a row is saved" do
      render_question(matrix)

      expect(page).to have_css ".dt-matrix > .js-matrix-live[role='status'][aria-live='polite']",
                               count: 1, visible: :all
    end

    it "stacks the rows from eight answers on" do
      render_question(matrix(answers: (1..8).map { |n| "Ort #{n}" }))

      expect(page).to have_css ".dt-matrix.-stacked"
    end

    it "says once at the question what each row allows and that every row is mandatory" do
      render_question(matrix)

      question_hint = page.find(".poll-question > .poll-question--hint")
      expect(question_hint).to have_text I18n.t("custom.polls.questions.hint.mandatory")
      expect(question_hint).to have_text I18n.t("custom.polls.questions.hint.matrix_multiple", count: 2)
      expect(page).not_to have_css ".dt-matrix--row .poll-question--mandatory"
      expect(page).to have_css ".dt-matrix--row[data-answer-mandatory='true']", count: 3
    end

    it "says one answer per row for single choice" do
      render_question(matrix(vote_type: "unique", mandatory: false))

      hint = I18n.t("custom.polls.questions.hint.matrix_unique")

      expect(page.find(".poll-question > .poll-question--hint")).to have_text hint
      expect(page).not_to have_text I18n.t("custom.polls.questions.hint.mandatory")
      expect(page).to have_css ".dt-matrix.js-poll-matrix[data-max='1']"
    end

    it "renders a bundle stacked, never as a table" do
      bundle = create(:poll_question, :bundle, poll: poll, title: "Where do you shop?")
      3.times { |n| create(:poll_question, poll: poll, parent_question: bundle, title: "Row #{n}") }

      render_question(bundle.reload)

      expect(page).not_to have_css ".dt-matrix"
      expect(page).to have_css ".poll-question--nested-question", count: 3
      expect(page).to have_text I18n.t("custom.polls.questions.hint.bundle", count: 3)
    end

    describe "inside a bundle" do
      let(:bundle) { create(:poll_question, :bundle, poll: poll, title: "About your first child") }

      def nested_matrix(**options)
        matrix(**options).tap { |question| question.update!(parent_question: bundle) }
      end

      it "draws the sub-question as a table beside the other sub-questions" do
        create(:poll_question, poll: poll, parent_question: bundle, title: "Age group")
        question = nested_matrix

        render_question(bundle.reload)

        expect(page).to have_css ".poll-question--nested-question-title", text: "Age group"
        expect(page).to have_css ".poll-question--nested-question-title", text: "Where do you shop?"
        expect(page).to have_css ".dt-matrix.js-poll-matrix[data-max='2']", count: 1
        expect(page).to have_css ".dt-matrix[style*='--dt-matrix-columns: 5']"
        expect(page).to have_css ".dt-matrix > .poll-question--nested-question.dt-matrix--row", count: 3
        expect(page).to have_css ".dt-matrix--row .poll-answer-group", count: 15
        expect(page).not_to have_css "#poll_question_#{question.id}_answers"
      end

      it "leaves the mandatory check to the rows and says what each row allows" do
        question = nested_matrix(vote_type: "unique", max_votes: 1)

        render_question(bundle.reload)

        wrapper = page.find("#poll_question_#{question.id}")
        expect(wrapper["data-answer-mandatory"]).to eq "false"
        expect(wrapper).to have_css ".dt-matrix--row[data-answer-mandatory='true']", count: 3
        hint = wrapper.find(".poll-question--hint", match: :first)
        expect(hint).to have_text I18n.t("custom.polls.questions.hint.mandatory")
        expect(hint).to have_text I18n.t("custom.polls.questions.hint.matrix_unique")
      end
    end
  end
end

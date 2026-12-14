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
               max_votes: 2, mandatory: true, switched_on: true)
      bundle = create(:poll_question, :bundle, poll: poll, title: "Where do you shop?", matrix: switched_on)
      Polls::MatrixBuilder.new(bundle, rows: "Lebensmittel\nKleidung\nElektronik", answers: answers,
                                       vote_type: vote_type, max_votes: max_votes, mandatory: mandatory).call
      bundle.reload
    end

    def render_question(question)
      render_inline Polls::Questions::QuestionComponent.new(question: question)
    end

    it "draws the rows as one table with the answers as columns" do
      render_question(matrix)

      expect(page).to have_css ".dt-matrix.js-poll-matrix[data-max='2']"
      expect(page).not_to have_css ".dt-matrix.-stacked"
      expect(page).to have_css ".dt-matrix[style*='--dt-matrix-columns: 5']"
      expect(page).to have_css ".dt-matrix--head[aria-hidden='true'] .dt-matrix--column", count: 5
      expect(page.all(".dt-matrix--head .dt-matrix--column").first).to have_text "Innenstadt"
      expect(page).to have_css ".dt-matrix > .poll-question--nested-question.dt-matrix--row", count: 3
      expect(page).to have_css ".dt-matrix--row [role='group'][aria-labelledby$='_title'] .poll-answer-group",
                               count: 15
      expect(page).to have_css ".dt-matrix--row .js-matrix-toggle[aria-expanded='true']", count: 3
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

    it "says once at the bundle what each row allows and that every row is mandatory" do
      render_question(matrix)

      bundle_hint = page.find(".poll-question > .poll-question--hint")
      expect(bundle_hint).to have_text I18n.t("custom.polls.questions.hint.mandatory")
      expect(bundle_hint).to have_text I18n.t("custom.polls.questions.hint.matrix_multiple", count: 2)
      expect(page).not_to have_css ".dt-matrix--row .poll-question--mandatory"
    end

    it "says one answer per row for single choice" do
      render_question(matrix(vote_type: "unique", mandatory: false))

      hint = I18n.t("custom.polls.questions.hint.matrix_unique")

      expect(page.find(".poll-question > .poll-question--hint")).to have_text hint
      expect(page).not_to have_text I18n.t("custom.polls.questions.hint.mandatory")
    end

    it "keeps a bundle without the switch as it was" do
      render_question(matrix(switched_on: false))

      expect(page).not_to have_css ".dt-matrix"
      expect(page).to have_css ".poll-question--nested-question", count: 3
      expect(page).to have_text I18n.t("custom.polls.questions.hint.bundle", count: 3)
    end

    it "shows a drifted matrix stacked as a bundle" do
      bundle = matrix
      create(:poll_question_answer, question: bundle.nested_questions.last, title: "Anderswo", given_order: 9)

      render_question(bundle.reload)

      expect(page).not_to have_css ".dt-matrix"
      expect(page).to have_css ".poll-question--nested-question", count: 3
    end
  end
end

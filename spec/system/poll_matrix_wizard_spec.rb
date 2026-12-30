require "rails_helper"

# In the wizard only the first question comes with the page; every further one is fetched
# when the citizen goes on. A matrix question that arrives that way has to behave like one
# that was there from the start (app/assets/javascripts/custom/poll_matrix.js).
describe "A matrix question in a later step of the wizard", type: :system do
  let(:phase) { create(:voting_phase, active: true) }
  let(:poll) { phase.poll.tap { |poll| poll.update!(live: true) } }
  let(:answers) { %w[Good Fair Poor] }
  let!(:first_matrix) { matrix("First matrix", 1, rows: %w[Cinema Theatre]) }

  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    poll.projekt_phase.settings
        .find_or_create_by!(key: "feature.resource.wizard_mode")
        .update!(value: "active")
    login_as(create(:user))
  end

  after { Capybara.current_window.resize_to(1200, 800) }

  def matrix(title, order, rows:, **attributes)
    question = create(:poll_question, :matrix, poll: poll, title: title, given_order: order, **attributes)
    builder = Polls::MatrixBuilder.new(question, rows: rows, answers: answers, vote_type: "unique")
    builder.call || raise(builder.errors.inspect)
    question
  end

  def visit_poll(width)
    Capybara.current_window.resize_to(width, 800)
    visit poll_path(poll.id)
    expect(page).to have_css("#poll_question_#{first_matrix.id} .dt-matrix--row.-open")
  end

  def go_on
    find(".js-question-wizard-next", match: :first).click
  end

  def row_box(question, title)
    row = question.rows.reload.find { |candidate| candidate.title == title }
    "#poll_question_row_#{row.id}"
  end

  # The next row opens once the answer is stored, so that is waited for first.
  def answer(question, row, title)
    box = "#{row_box(question, row)}_answers"
    within(box) { click_button title }
    expect(page).to have_css("#{box} .js-question-answered", visible: :all, wait: 15)
  end

  # The questions are swiped like cards: a click before the swipe is over goes astray.
  def expect_shown(question)
    expect(page).to have_css(".js-question-wizard-item.-visible #poll_question_#{question.id}")
    expect(page).to have_no_css(".question-wizard--questions > [aria-hidden='true']", visible: :all)
  end

  def expect_open(question, title)
    expect_shown(question.parent_question || question)
    within(".js-question-wizard-item.-visible #poll_question_#{question.id}") do
      expect(page).to have_css(".dt-matrix.-accordion")
      expect(page).to have_css(".dt-matrix--row.-open", count: 1)
      expect(page).to have_css(".dt-matrix--row.-open", text: title)
      expect(page).to have_button("Good", count: 1)
    end
  end

  context "on a phone" do
    it "opens one row at a time and the next one after an answer" do
      second_matrix = matrix("Second matrix", 2, rows: %w[Forest River Meadow])
      visit_poll(360)

      expect_open(first_matrix, "Cinema")
      go_on

      expect_open(second_matrix, "Forest")
      answer(second_matrix, "Forest", "Fair")

      expect_open(second_matrix, "River")
      expect(find("#{row_box(second_matrix, "Forest")}_chosen")).to have_text("Fair")
    end

    it "opens and closes a row by its name" do
      second_matrix = matrix("Second matrix", 2, rows: %w[Forest River Meadow])
      visit_poll(360)
      go_on
      expect_open(second_matrix, "Forest")

      find("[aria-controls='#{row_box(second_matrix, "Forest").delete("#")}_answers']").click
      find("[aria-controls='#{row_box(second_matrix, "Meadow").delete("#")}_answers']").click

      expect_open(second_matrix, "Meadow")
    end

    it "keeps a matrix as it was left when the citizen goes back to it" do
      second_matrix = matrix("Second matrix", 2, rows: %w[Forest River])
      visit_poll(360)
      answer(first_matrix, "Cinema", "Poor")
      expect_open(first_matrix, "Theatre")

      go_on
      expect_shown(second_matrix)
      find(".js-question-wizard-prev", match: :first).click

      expect_open(first_matrix, "Theatre")
    end

    it "does the same for a matrix inside a bundle" do
      bundle = create(:poll_question, poll: poll, bundle_question: true, title: "Bundle", given_order: 2)
      nested = matrix("Nested matrix", 1, rows: %w[Forest River], parent_question_id: bundle.id)
      visit_poll(360)
      go_on

      expect_open(nested, "Forest")
      answer(nested, "Forest", "Good")

      expect_open(nested, "River")
    end

    it "works when the first question is not a matrix" do
      first_matrix.destroy!
      single = create(:poll_question, poll: poll, title: "Single choice", given_order: 1)
      create(:poll_question_answer, question: single, title: "Yes")
      later = matrix("Later matrix", 2, rows: %w[Forest River])

      Capybara.current_window.resize_to(360, 800)
      visit poll_path(poll.id)
      expect(page).to have_button("Yes")
      go_on

      expect_open(later, "Forest")
      find("[aria-controls='#{row_box(later, "River").delete("#")}_answers']").click
      expect(page).to have_css("#{row_box(later, "River")}_answers", visible: :visible)
    end
  end

  context "on a desktop" do
    it "keeps the table for a matrix that fits" do
      second_matrix = matrix("Second matrix", 2, rows: %w[Forest River])
      visit_poll(1200)
      go_on

      within(".js-question-wizard-item.-visible #poll_question_#{second_matrix.id}") do
        expect(page).to have_css(".dt-matrix:not(.-accordion)")
        expect(page).to have_button("Good", count: 2)
      end
    end

    context "with more answers than a table holds" do
      let(:answers) { %w[Good Fair Poor Bad Never Often Seldom Always] }

      it "opens one row at a time" do
        second_matrix = matrix("Second matrix", 2, rows: %w[Forest River])
        visit_poll(1200)
        go_on

        expect_open(second_matrix, "Forest")
      end
    end
  end
end

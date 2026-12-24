require "rails_helper"

# The results of a matrix question: a table from 768 px, bars per row below it, no matter
# whether the question stands alone or inside a bundle.
describe "Results of a matrix question", type: :system do
  let(:phase) { create(:voting_phase, active: true) }
  let(:poll) { phase.poll.tap { |poll| poll.update!(live: true, results_enabled: true) } }
  let(:bundle) { create(:poll_question, poll: poll, bundle_question: true, title: "Bundle", given_order: 2) }

  before { login_as(create(:administrator).user) }

  after { Capybara.current_window.resize_to(1200, 800) }

  def matrix(title, **attributes)
    question = create(:poll_question, :matrix, poll: poll, title: title, **attributes)
    builder = Polls::MatrixBuilder.new(question, rows: %w[Forest River], answers: %w[Good Fair Poor],
                                                 vote_type: "unique")
    builder.call || raise(builder.errors.inspect)

    question.reload.rows.each { |row| 2.times { vote(question, row, "Poor") } }
    vote(question, question.rows.first, "Good")
    question
  end

  def vote(question, row, title)
    option = question.question_answers.find { |answer| answer.title == title }
    question.answers.create!(author: create(:user), row: row, question_answer: option, answer: title)
  end

  def visit_results(width)
    Capybara.current_window.resize_to(width, 800)
    visit results_poll_path(poll.id)
    expect(page).to have_css(".dt-results")
  end

  def sideways_scroll
    page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
  end

  it "shows a matrix inside a bundle as a table on a desktop, like one that stands alone" do
    matrix("Alone", given_order: 1)
    matrix("In the bundle", given_order: 1, parent_question_id: bundle.id)

    visit_results(1200)

    expect(page).to have_css("table.dt-result-matrix", count: 2)
    expect(page).to have_no_css(".dt-result-matrix-bars")

    within(".dt-result-sub.-matrix") do
      expect(all("thead th").map(&:text).first(3)).to eq %w[Good Fair Poor]
      expect(all("tbody th").map(&:text)).to eq %w[Forest River]
      expect(all("tbody tr").first.all(".dt-result-matrix--cell strong").map(&:text)).to eq %w[33% 0% 67%]
      expect(all(".dt-result-matrix--people").map(&:text)).to eq %w[3 2]
    end
  end

  it "does the same in a bundle that is repeated per answer" do
    context = create(:poll_question, poll: poll, title: "Which district?", given_order: 1)
    create(:poll_question_answer, question: context, title: "North")
    create(:poll_question_answer, question: context, title: "South")
    bundle.update!(contextualize_by_poll_question_id: context.id)
    matrix("In the bundle", given_order: 1, parent_question_id: bundle.id)
    bundle.reload.regenerate_contexted_clones

    visit_results(1200)

    expect(page).to have_css(".dt-result-sub.-matrix table.dt-result-matrix", minimum: 2)
    expect(page).to have_no_css(".dt-result-matrix-bars")
  end

  it "shows the bars of the rows on a phone, without scrolling sideways" do
    matrix("In the bundle", given_order: 1, parent_question_id: bundle.id)

    visit_results(360)

    expect(page).to have_no_css("table.dt-result-matrix")
    within(".dt-result-sub.-matrix") do
      expect(page).to have_css(".dt-result-matrix-bars .dt-result-sub", count: 2)
    end
    expect(sideways_scroll).to eq 0
  end
end

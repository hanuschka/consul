require "rails_helper"

describe ProjektEvaluations::AggregateStatistics do
  let(:poll) { create(:poll) }
  let(:question) do
    create(:poll_question, :matrix, poll: poll,
                                    votation_type: VotationType.new(vote_type: :matrix, max_votes: 1))
  end

  before do
    Polls::MatrixBuilder.new(question, rows: "Lebensmittel\nKleidung", answers: "oft\nnie",
                                       vote_type: "unique").call
  end

  def vote(row_title, answer_title)
    row = question.rows.find { |candidate| candidate.title == row_title }
    option = question.question_answers.find { |answer| answer.title == answer_title }
    question.answers.create!(author: create(:user), row: row, question_answer: option)
  end

  def matrix_data
    poll_data = described_class.new(poll.projekt_phase.projekt).send(:collect_single_poll, poll)

    poll_data[:questions].find { |data| data[:id] == question.id }
  end

  it "counts the votes per row and answer" do
    vote("Lebensmittel", "oft")
    vote("Lebensmittel", "oft")
    vote("Lebensmittel", "nie")
    vote("Kleidung", "nie")

    data = matrix_data

    expect(data[:vote_type]).to eq "matrix"
    expect(data[:answers]).to be_empty

    rows = data[:nested_questions]
    expect(rows.map { |row| row[:title] }).to eq %w[Lebensmittel Kleidung]
    expect(rows.map { |row| row[:id] }).to eq question.rows.map { |row| "row-#{row.id}" }
    expect(rows.first[:answers].map { |answer| [answer[:title], answer[:count]] }).to eq [["oft", 2], ["nie", 1]]
    expect(rows.second[:answers].map { |answer| [answer[:title], answer[:count]] }).to eq [["oft", 0], ["nie", 1]]
  end

  it "counts a matrix as one question, not one per row" do
    poll_data = described_class.new(poll.projekt_phase.projekt).send(:collect_single_poll, poll)

    expect(poll_data[:questions_count]).to eq 1
  end

  it "adds the results counted at a polling station to their row" do
    row = question.rows.first
    option = question.question_answers.find { |answer| answer.title == "oft" }
    Poll::PartialResult.new(question: question, row: row, question_answer: option, answer: "oft", amount: 5,
                            origin: "booth", author: create(:user)).save!(validate: false)

    expect(matrix_data[:nested_questions].first[:answers].first[:count]).to eq 5
  end
end

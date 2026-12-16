require "rails_helper"

describe Polls::AnswerCrossFigures do
  let(:poll) { create(:poll) }
  let(:matrix) do
    create(:poll_question, :matrix, poll: poll, given_order: 1,
                                    votation_type: VotationType.new(vote_type: :matrix, max_votes: 1))
  end
  let(:other) { create(:poll_question, poll: poll, given_order: 2) }
  let!(:yes) { create(:poll_question_answer, question: other, title: "Ja", given_order: 1) }
  let!(:no) { create(:poll_question_answer, question: other, title: "Nein", given_order: 2) }
  let(:often) { matrix.question_answers.find { |answer| answer.title == "oft" } }

  before do
    Polls::MatrixBuilder.new(matrix, rows: "Lebensmittel\nKleidung", answers: "oft\nnie", vote_type: "unique").call
  end

  def citizen(row_title, other_answer)
    user = create(:user)
    row = matrix.rows.find { |candidate| candidate.title == row_title }
    matrix.answers.create!(author: user, row: row, question_answer: often)
    other.answers.create!(author: user, question_answer: other_answer)
  end

  it "counts only the people who chose the answer in the given row" do
    citizen("Lebensmittel", yes)
    citizen("Lebensmittel", yes)
    citizen("Kleidung", no)

    figures = described_class.new(often, row: matrix.rows.first)
    counts = figures.questions.find { |data| data["id"] == other.id }["answers"]
      .to_h { |answer| [answer["title"], answer["count"]] }

    expect(counts).to eq("Ja" => 2, "Nein" => 0)
  end

  it "counts every row without a row given" do
    citizen("Lebensmittel", yes)
    citizen("Kleidung", no)

    counts = described_class.new(often).questions.find { |data| data["id"] == other.id }["answers"]
      .to_h { |answer| [answer["title"], answer["count"]] }

    expect(counts).to eq("Ja" => 1, "Nein" => 1)
  end
end

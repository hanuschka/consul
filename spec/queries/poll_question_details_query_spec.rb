require "rails_helper"

describe PollQuestionDetailsQuery do
  let(:poll) { create(:poll) }
  let(:base) { create(:poll_question, poll: poll, given_order: 1) }
  let!(:yes) { create(:poll_question_answer, question: base, title: "Ja", given_order: 1) }
  let(:matrix) do
    create(:poll_question, :matrix, poll: poll, given_order: 2,
                                    votation_type: VotationType.new(vote_type: :matrix, max_votes: 1))
  end

  before do
    Polls::MatrixBuilder.new(matrix, rows: "Parken\nRadwege", answers: "zufrieden\nunzufrieden",
                                     vote_type: "unique").call
  end

  def matrix_vote(user, row_title, answer_title)
    row = matrix.rows.find { |candidate| candidate.title == row_title }
    option = matrix.question_answers.find { |answer| answer.title == answer_title }
    matrix.answers.create!(author: user, row: row, question_answer: option)
  end

  it "shows another matrix question row by row" do
    user = create(:user)
    base.answers.create!(author: user, question_answer: yes)
    matrix_vote(user, "Parken", "zufrieden")
    matrix_vote(user, "Radwege", "unzufrieden")

    groups = described_class.new(base).crossectional_for_answer(yes)[:groups]
    counts = groups.to_h do |group|
      [group[:question], group[:answers].to_h { |answer| [answer[:title], answer[:count]] }]
    end

    expect(counts).to eq(
      "#{matrix.title}: Parken" => { "zufrieden" => 1, "unzufrieden" => 0 },
      "#{matrix.title}: Radwege" => { "zufrieden" => 0, "unzufrieden" => 1 }
    )
  end
end

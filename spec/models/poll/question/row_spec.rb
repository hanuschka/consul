require "rails_helper"

describe Poll::Question::Row do
  let(:question) { create(:poll_question, :matrix) }

  it "is valid with a title and an order" do
    expect(build(:poll_question_row, question: question)).to be_valid
  end

  it "requires a title" do
    expect(build(:poll_question_row, question: question, title: "")).not_to be_valid
  end

  it "keeps the order unique within its question" do
    create(:poll_question_row, question: question, given_order: 1)

    expect(build(:poll_question_row, question: question, given_order: 1)).not_to be_valid
    expect(build(:poll_question_row, given_order: 1)).to be_valid
  end

  it "is listed by its question in order" do
    second = create(:poll_question_row, question: question, given_order: 2)
    first = create(:poll_question_row, question: question, given_order: 1)

    expect(question.rows).to eq([first, second])
  end

  it "lets a matrix question with votes be deleted, keeping the votes without their row" do
    row = create(:poll_question_row, question: question)
    option = create(:poll_question_answer, question: question)
    vote = question.answers.create!(author: create(:user), row: row, question_answer: option)

    question.destroy!

    expect(Poll::Question.with_deleted.find(question.id).hidden_at).to be_present
    expect(Poll::Question::Row.where(id: row.id)).to be_empty
    expect(vote.reload.row_id).to be_nil
  end
end

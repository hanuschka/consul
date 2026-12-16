require "rails_helper"

describe "Matrix votes", type: :request do
  let(:poll) { create(:poll) }
  let(:participant) { create(:administrator).user }
  let(:max_votes) { 1 }
  let(:question) do
    create(:poll_question, :matrix, poll: poll, given_order: 1, answer_mandatory: true,
                                    votation_type: VotationType.new(vote_type: :matrix, max_votes: max_votes))
  end
  let(:first_row) { question.rows.first }
  let(:second_row) { question.rows.second }

  before do
    Polls::MatrixBuilder.new(question, rows: "Lebensmittel\nKleidung", answers: "oft\nmanchmal\nnie",
                                       vote_type: max_votes > 1 ? "multiple" : "unique",
                                       max_votes: max_votes, mandatory: true).call
    login_as(participant)
  end

  def option(title)
    question.question_answers.find { |answer| answer.title == title }
  end

  def vote(row, title)
    post answer_question_path(question, answer: title, question_answer_id: option(title).id, row_id: row.id),
         xhr: true
  end

  def votes_in(row)
    question.answers.where(author: participant, row: row).map(&:answer)
  end

  it "records the vote with its row" do
    vote(first_row, "oft")

    expect(response).to have_http_status(:ok)
    expect(votes_in(first_row)).to eq ["oft"]
    expect(votes_in(second_row)).to be_empty
  end

  it "replaces the earlier choice in a row with one answer per row" do
    vote(first_row, "oft")
    vote(first_row, "nie")
    vote(second_row, "manchmal")

    expect(votes_in(first_row)).to eq ["nie"]
    expect(votes_in(second_row)).to eq ["manchmal"]
  end

  context "with several answers per row" do
    let(:max_votes) { 2 }

    it "keeps each answer and refuses one more than the maximum of the row" do
      vote(first_row, "oft")
      vote(first_row, "manchmal")
      vote(first_row, "nie")
      vote(second_row, "nie")

      expect(votes_in(first_row)).to contain_exactly("oft", "manchmal")
      expect(votes_in(second_row)).to eq ["nie"]
    end
  end

  it "takes a vote back without touching the other row" do
    vote(first_row, "oft")
    vote(second_row, "nie")
    answer = question.answers.find_by(author: participant, row: first_row)

    delete question_answer_path(question, answer), xhr: true

    expect(votes_in(first_row)).to be_empty
    expect(votes_in(second_row)).to eq ["nie"]
  end

  it "refuses a vote without a row" do
    expect do
      post answer_question_path(question, answer: "oft", question_answer_id: option("oft").id), xhr: true
    end.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "counts the mandatory matrix as answered only once every row has a vote" do
    traversal = -> { Polls::BallotTraversalQuery.for(poll: poll, user: participant) }

    vote(first_row, "oft")
    expect(traversal.call.owed_questions).to include(question)

    vote(second_row, "nie")
    expect(traversal.call.owed_questions).not_to include(question)
  end
end

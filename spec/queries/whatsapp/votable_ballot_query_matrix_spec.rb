require "rails_helper"

describe Whatsapp::VotableBallotQuery do
  it "does not take a matrix question in the chat, so the poll is sent to the web page" do
    matrix = create(:poll_question, :matrix)
    Polls::MatrixBuilder.new(matrix, rows: "Parken\nRadwege", answers: "gut\nschlecht", vote_type: "unique").call

    expect(described_class.answerable?(matrix)).to be false
  end
end

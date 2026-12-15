require "rails_helper"

describe Polls::MatrixBuilder do
  let(:poll) { create(:poll) }
  let(:question) { create(:poll_question, :matrix, poll: poll) }

  def build_matrix(rows:, answers:, vote_type: "unique", max_votes: nil, mandatory: false)
    Polls::MatrixBuilder.new(question, rows: rows, answers: answers, vote_type: vote_type,
                                       max_votes: max_votes, mandatory: mandatory)
  end

  def row_titles
    question.reload.rows.map(&:title)
  end

  def answer_titles
    question.reload.question_answers.sort_by(&:given_order).map(&:title)
  end

  def go_live_with_voter
    poll.update!(live: true)
    Poll::Voter.create!(poll: poll, user: create(:user), origin: "web")
  end

  describe ".lines" do
    it "takes one entry per line, without blank lines and surrounding spaces" do
      expect(Polls::MatrixBuilder.lines("  Obst \n\n Gemüse\r\n  \nBrot")).to eq %w[Obst Gemüse Brot]
    end

    it "takes a list as it is, without blanks" do
      expect(Polls::MatrixBuilder.lines(["Obst", " ", "Brot "])).to eq %w[Obst Brot]
    end
  end

  it "creates the rows and the answers once, in the given order" do
    builder = build_matrix(rows: "Obst und Gemüse\nBackwaren\nGetränke",
                           answers: "Innenstadt\nOrtsteil\nOnline\nGar nicht",
                           vote_type: "multiple", max_votes: 2, mandatory: true)

    expect(builder.call).to be true

    expect(row_titles).to eq ["Obst und Gemüse", "Backwaren", "Getränke"]
    expect(answer_titles).to eq ["Innenstadt", "Ortsteil", "Online", "Gar nicht"]
    expect(question.votation_type.reload.max_votes).to eq 2
    expect(question).to be_answer_mandatory
    expect(question.nested_questions).to be_empty
  end

  it "stores one answer per row as a maximum of 1" do
    build_matrix(rows: "Erste Zeile", answers: "Ja\nNein").call

    expect(question.votation_type.reload.max_votes).to eq 1
  end

  it "keeps ids when lines are reordered" do
    build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein\nWeiß nicht").call
    row_ids = question.rows.to_h { |row| [row.title, row.id] }
    answer_ids = question.question_answers.to_h { |answer| [answer.title, answer.id] }

    expect(build_matrix(rows: "Zweite Zeile\nErste Zeile", answers: "Weiß nicht\nJa\nNein").call).to be true

    expect(row_titles).to eq ["Zweite Zeile", "Erste Zeile"]
    expect(question.rows.map(&:id)).to eq row_ids.values_at("Zweite Zeile", "Erste Zeile")
    expect(answer_titles).to eq ["Weiß nicht", "Ja", "Nein"]
    expect(question.question_answers.sort_by(&:given_order).map(&:id))
      .to eq answer_ids.values_at("Weiß nicht", "Ja", "Nein")
  end

  it "renames the leftover line" do
    build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein").call
    second_row_id = question.rows.last.id

    expect(build_matrix(rows: "Erste Zeile\nAndere Zeile", answers: "Ja\nNein").call).to be true

    expect(row_titles).to eq ["Erste Zeile", "Andere Zeile"]
    expect(question.rows.last.id).to eq second_row_id
  end

  it "adds and removes rows and answers" do
    build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein\nWeiß nicht").call

    expect(build_matrix(rows: "Erste Zeile\nDritte Zeile\nVierte Zeile", answers: "Ja\nNein").call).to be true

    expect(row_titles).to eq ["Erste Zeile", "Dritte Zeile", "Vierte Zeile"]
    expect(answer_titles).to eq %w[Ja Nein]
  end

  it "removes a row with its test votes while the poll is in test mode" do
    build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein").call
    second_row = question.rows.last
    question.answers.create!(author: create(:user), row: second_row,
                             question_answer: question.question_answers.first)

    expect(build_matrix(rows: "Erste Zeile", answers: "Ja\nNein").call).to be true

    expect(row_titles).to eq ["Erste Zeile"]
    expect(Poll::Answer.where(row_id: second_row.id)).to be_empty
  end

  it "names every problem with the lines and saves nothing" do
    builder = build_matrix(rows: "Zeile\nZeile\nAb", answers: "Ja\nJa", vote_type: "ranking")

    expect(builder.call).to be false
    expect(builder.errors).to contain_exactly(:rows_duplicate, :rows_too_short, :answers_duplicate, :vote_type)
    expect(question.reload.rows).to be_empty
  end

  it "needs at least one row and two answers" do
    builder = build_matrix(rows: "", answers: "Ja")

    expect(builder.call).to be false
    expect(builder.errors).to contain_exactly(:rows_blank, :answers_too_few)
  end

  it "keeps the maximum between 2 and the number of answers" do
    builder = build_matrix(rows: "Erste Zeile", answers: "Ja\nNein", vote_type: "multiple", max_votes: 3)

    expect(builder.call).to be false
    expect(builder.errors).to eq [:max_votes]
  end

  it "refuses renames, removals and another kind of choice once the poll has voters" do
    build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein\nWeiß nicht").call
    go_live_with_voter

    renamed = build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nEher nein\nWeiß nicht")
    removed_row = build_matrix(rows: "Erste Zeile", answers: "Ja\nNein\nWeiß nicht")
    removed_answer = build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein")
    renamed_row = build_matrix(rows: "Zweite Zeile\nDritte Zeile", answers: "Ja\nNein\nWeiß nicht")
    other_type = build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein\nWeiß nicht",
                              vote_type: "multiple", max_votes: 2)

    [renamed, removed_row, removed_answer, renamed_row, other_type].each do |builder|
      expect(builder.call).to be false
      expect(builder.errors).to eq [:locked]
    end

    expect(row_titles).to eq ["Erste Zeile", "Zweite Zeile"]
    expect(answer_titles).to eq ["Ja", "Nein", "Weiß nicht"]
    expect(question.votation_type.reload.max_votes).to eq 1
  end

  it "still adds a row and an answer once the poll has voters" do
    build_matrix(rows: "Erste Zeile", answers: "Ja\nNein").call
    go_live_with_voter

    expect(build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein\nWeiß nicht").call).to be true

    expect(row_titles).to eq ["Erste Zeile", "Zweite Zeile"]
    expect(answer_titles).to eq ["Ja", "Nein", "Weiß nicht"]
  end
end

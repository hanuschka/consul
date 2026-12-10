require "rails_helper"

describe Polls::MatrixBuilder do
  let(:poll) { create(:poll) }
  let(:bundle) { create(:poll_question, :bundle, poll: poll, matrix: true) }

  def build_matrix(rows:, answers:, vote_type: "unique", max_votes: nil, mandatory: false)
    Polls::MatrixBuilder.new(bundle, rows: rows, answers: answers, vote_type: vote_type,
                                max_votes: max_votes, mandatory: mandatory)
  end

  def rows_of(question)
    question.reload.nested_questions.to_a
  end

  def titles_of(row)
    row.question_answers.sort_by(&:given_order).map(&:title)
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

  it "creates the rows and their answers in the given order" do
    builder = build_matrix(rows: "Obst und Gemüse\nBackwaren\nGetränke",
                           answers: "Innenstadt\nOrtsteil\nOnline\nGar nicht",
                           vote_type: "multiple", max_votes: 2, mandatory: true)

    expect(builder.call).to be true

    rows = rows_of(bundle)
    expect(rows.map(&:title)).to eq ["Obst und Gemüse", "Backwaren", "Getränke"]
    expect(rows.map { |row| titles_of(row) }.uniq).to eq [%w[Innenstadt Ortsteil Online Gar\ nicht]]
    expect(rows.map(&:vote_type).uniq).to eq ["multiple"]
    expect(rows.map(&:max_votes).uniq).to eq [2]
    expect(rows.map(&:answer_mandatory).uniq).to eq [true]
    expect(rows.map(&:author_id).uniq).to eq [bundle.author_id]
    expect(bundle.reload).to be_show_as_matrix
  end

  it "keeps ids when lines are reordered" do
    build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein\nWeiß nicht").call
    row_ids = rows_of(bundle).to_h { |row| [row.title, row.id] }
    answer_ids = rows_of(bundle).first.question_answers.to_h { |answer| [answer.title, answer.id] }

    expect(build_matrix(rows: "Zweite Zeile\nErste Zeile", answers: "Weiß nicht\nJa\nNein").call).to be true

    rows = rows_of(bundle)
    expect(rows.map(&:title)).to eq ["Zweite Zeile", "Erste Zeile"]
    expect(rows.map(&:id)).to eq [row_ids["Zweite Zeile"], row_ids["Erste Zeile"]]

    first = rows.find { |row| row.title == "Erste Zeile" }
    expect(titles_of(first)).to eq ["Weiß nicht", "Ja", "Nein"]
    expect(first.question_answers.sort_by(&:given_order).map(&:id))
      .to eq [answer_ids["Weiß nicht"], answer_ids["Ja"], answer_ids["Nein"]]
  end

  it "renames the leftover line" do
    build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein").call
    row = rows_of(bundle).second
    answer = row.question_answers.find_by(given_order: 2)

    expect(build_matrix(rows: "Erste Zeile\nAndere Zeile", answers: "Ja\nEher nein").call).to be true

    expect(row.reload.title).to eq "Andere Zeile"
    expect(answer.reload.title).to eq "Eher nein"
  end

  it "adds and removes rows and answers" do
    build_matrix(rows: "Erste Zeile\nZweite Zeile\nDritte Zeile", answers: "Ja\nNein\nWeiß nicht").call

    expect(build_matrix(rows: "Erste Zeile\nDritte Zeile\nVierte Zeile\nFünfte Zeile",
                        answers: "Ja\nNein").call).to be true

    rows = rows_of(bundle)
    expect(rows.map(&:title)).to eq ["Erste Zeile", "Dritte Zeile", "Vierte Zeile", "Fünfte Zeile"]
    expect(rows.map { |row| titles_of(row) }.uniq).to eq [%w[Ja Nein]]
  end

  it "rolls back when a line is duplicated" do
    build_matrix(rows: "Erste Zeile", answers: "Ja\nNein").call

    builder = build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein\nJa")

    expect { expect(builder.call).to be false }
      .not_to change { [Poll::Question.count, Poll::Question::Answer.count] }
    expect(builder.errors).to include(:answers_duplicate)
  end

  it "names every problem with the lines" do
    builder = build_matrix(rows: "Bio\nBio", answers: "Ja", vote_type: "rating_scale")

    expect(builder.call).to be false
    expect(builder.errors).to include(:rows_duplicate, :rows_too_short, :answers_too_few, :vote_type)
    expect(build_matrix(rows: "", answers: "Ja\nNein").tap(&:call).errors).to include(:rows_blank)
  end

  it "keeps the maximum between 2 and the number of answers" do
    builder = build_matrix(rows: "Erste Zeile", answers: "Ja\nNein", vote_type: "multiple", max_votes: 3)

    expect(builder.call).to be false
    expect(builder.errors).to eq [:max_votes]
  end

  it "refuses renames and removals once the poll has voters" do
    build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein\nWeiß nicht").call
    go_live_with_voter

    renamed = build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nEher nein\nWeiß nicht")
    removed_row = build_matrix(rows: "Erste Zeile", answers: "Ja\nNein\nWeiß nicht")
    removed_answer = build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein")
    other_type = build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein\nWeiß nicht",
                              vote_type: "multiple", max_votes: 2)

    [renamed, removed_row, removed_answer, other_type].each do |builder|
      expect(builder.call).to be false
      expect(builder.errors).to eq [:locked]
    end

    rows = rows_of(bundle)
    expect(rows.map(&:title)).to eq ["Erste Zeile", "Zweite Zeile"]
    expect(rows.map { |row| titles_of(row) }.uniq).to eq [["Ja", "Nein", "Weiß nicht"]]
    expect(rows.map(&:vote_type).uniq).to eq ["unique"]
  end

  it "still adds a row and an answer once the poll has voters" do
    build_matrix(rows: "Erste Zeile", answers: "Ja\nNein").call
    go_live_with_voter

    expect(build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein\nWeiß nicht").call).to be true
    expect(rows_of(bundle).map { |row| titles_of(row) }.uniq).to eq [["Ja", "Nein", "Weiß nicht"]]
  end

  it "refuses renaming a row once the poll has voters, so no votes move to another row" do
    build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein").call
    go_live_with_voter

    builder = build_matrix(rows: "Zweite Zeile\nDritte Zeile", answers: "Ja\nNein")

    expect(builder.call).to be false
    expect(builder.errors).to eq [:locked]
    expect(rows_of(bundle).map(&:title)).to eq ["Erste Zeile", "Zweite Zeile"]
  end

  context "with another question contextualized by a row" do
    let!(:dependent) do
      build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein\nWeiß nicht").call
      create(:poll_question, poll: poll, contextualize_by_question: rows_of(bundle).first)
        .tap(&:regenerate_contexted_clones)
    end

    it "removes an answer the clones of that question point to" do
      expect(dependent.contexted_clones.count).to eq 3

      expect(build_matrix(rows: "Erste Zeile\nZweite Zeile", answers: "Ja\nNein").call).to be true

      expect(titles_of(rows_of(bundle).first)).to eq %w[Ja Nein]
    end

    it "refuses removing that row" do
      builder = build_matrix(rows: "Zweite Zeile", answers: "Ja\nNein\nWeiß nicht")

      expect(builder.call).to be false
      expect(builder.errors).to eq [:rows_in_use]
      expect(rows_of(bundle).map(&:title)).to eq ["Erste Zeile", "Zweite Zeile"]
    end
  end
end

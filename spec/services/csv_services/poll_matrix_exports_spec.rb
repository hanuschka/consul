require "rails_helper"

describe "CSV exports of a matrix question" do
  let(:poll) { create(:poll) }
  let(:matrix) do
    create(:poll_question, :matrix, poll: poll, given_order: 1, title: "Zufriedenheit",
                                    votation_type: VotationType.new(vote_type: :matrix, max_votes: 1))
  end
  let(:other) { create(:poll_question, poll: poll, given_order: 2, title: "Wohnort") }
  let!(:city) { create(:poll_question_answer, question: other, title: "Stadt", given_order: 1) }
  let!(:village) { create(:poll_question_answer, question: other, title: "Dorf", given_order: 2) }

  before do
    Polls::MatrixBuilder.new(matrix, rows: "Parken\nRadwege", answers: "zufrieden\nunzufrieden",
                                     vote_type: "unique").call

    first = create(:user)
    matrix_vote(first, "Parken", "zufrieden")
    matrix_vote(first, "Radwege", "unzufrieden")
    other.answers.create!(author: first, question_answer: city)

    second = create(:user)
    matrix_vote(second, "Parken", "unzufrieden")
    other.answers.create!(author: second, question_answer: village)
  end

  def matrix_vote(user, row_title, answer_title)
    row = matrix.rows.find { |candidate| candidate.title == row_title }
    option = matrix.question_answers.find { |answer| answer.title == answer_title }
    matrix.answers.create!(author: user, row: row, question_answer: option)
  end

  def parse(csv)
    CSV.parse(csv, col_sep: ";")
  end

  it "names the row of every single matrix vote" do
    rows = parse(CsvServices::PollIndividualAnswersExporter.new(poll).call)
    header = rows.first
    matrix_lines = rows.drop(1).select { |line| line[header.index("Frage")] == "Zufriedenheit" }

    expect(header).to include("Zeile")
    expect(matrix_lines.map { |line| [line[header.index("Zeile")], line[header.index("Antwort")]] })
      .to contain_exactly(%w[Parken zufrieden], %w[Radwege unzufrieden], %w[Parken unzufrieden])
  end

  it "lists the totals of a matrix row by row" do
    lines = parse(CsvServices::PollAnswersVotesExporter.new(poll).call)
    parken = lines.index { |line| line.first.to_s.start_with?("Zufriedenheit: Parken") }
    radwege = lines.index { |line| line.first.to_s.start_with?("Zufriedenheit: Radwege") }

    expect(lines[parken].first).to include("Antwortende: 2")
    expect(lines[parken + 1].first(2)).to eq %w[zufrieden 1]
    expect(lines[parken + 2].first(2)).to eq %w[unzufrieden 1]
    expect(lines[radwege + 1].first(2)).to eq %w[zufrieden 0]
    expect(lines[radwege + 2].first(2)).to eq %w[unzufrieden 1]
  end

  it "crosses the cells of a matrix with the answers of another question" do
    lines = parse(CsvServices::PollQuestionAnswersVotesExporter.new(other).call)
    header = lines.first
    parken_zufrieden = lines.find { |line| line.first(2) == ["Zufriedenheit: Parken", "zufrieden"] }
    parken_unzufrieden = lines.find { |line| line.first(2) == ["Zufriedenheit: Parken", "unzufrieden"] }

    expect(header.values_at(2, 4)).to eq ["Stadt (1)", "Dorf (1)"]
    expect(parken_zufrieden.values_at(2, 4)).to eq %w[1 0]
    expect(parken_unzufrieden.values_at(2, 4)).to eq %w[0 1]
  end

  it "uses row and answer as columns when the matrix is the base of the cross-tab" do
    header = parse(CsvServices::PollQuestionAnswersVotesExporter.new(matrix).call).first

    expect(header.values_at(2, 4, 6, 8)).to eq [
      "Parken: zufrieden (1)", "Parken: unzufrieden (1)", "Radwege: zufrieden (0)", "Radwege: unzufrieden (1)"
    ]
  end

  describe "inside a bundle" do
    let(:bundle) { create(:poll_question, :bundle, poll: poll, given_order: 1, title: "Ihr Viertel") }
    let(:matrix) do
      create(:poll_question, :matrix, poll: poll, parent_question: bundle, title: "Zufriedenheit",
                                      votation_type: VotationType.new(vote_type: :matrix, max_votes: 1))
    end

    it "lists the totals of the matrix row by row under its bundle" do
      lines = parse(CsvServices::PollAnswersVotesExporter.new(poll).call)
      bundle_line = lines.index { |line| line.first.to_s.start_with?("Ihr Viertel") }
      parken = lines.index { |line| line.first.to_s.start_with?("Zufriedenheit: Parken") }
      radwege = lines.index { |line| line.first.to_s.start_with?("Zufriedenheit: Radwege") }

      expect(parken).to be > bundle_line
      expect(lines[parken].first).to include("Antwortende: 2")
      expect(lines[parken + 1].first(2)).to eq %w[zufrieden 1]
      expect(lines[parken + 2].first(2)).to eq %w[unzufrieden 1]
      expect(lines[radwege + 1].first(2)).to eq %w[zufrieden 0]
      expect(lines[radwege + 2].first(2)).to eq %w[unzufrieden 1]
      expect(lines.map(&:first)).not_to include("Zufriedenheit (Antwortende: 2)")
    end

    it "crosses the cells of the matrix with the answers of another question" do
      lines = parse(CsvServices::PollQuestionAnswersVotesExporter.new(other).call)
      label = "Zufriedenheit (Ihr Viertel): Parken"
      parken_zufrieden = lines.find { |line| line.first(2) == [label, "zufrieden"] }
      parken_unzufrieden = lines.find { |line| line.first(2) == [label, "unzufrieden"] }

      expect(parken_zufrieden.values_at(2, 4)).to eq %w[1 0]
      expect(parken_unzufrieden.values_at(2, 4)).to eq %w[0 1]
    end
  end

  it "keeps the columns of the single answers as they were for a poll without a matrix question" do
    plain_poll = create(:poll)
    question = create(:poll_question, poll: plain_poll)
    option = create(:poll_question_answer, question: question, title: "Ja")
    question.answers.create!(author: create(:user), question_answer: option)

    header = parse(CsvServices::PollIndividualAnswersExporter.new(plain_poll).call).first

    expect(header).not_to include("Zeile")
    expect(header.index("Antwort")).to eq 2
  end
end

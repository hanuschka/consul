require "rails_helper"

describe Polls::ResultFigures do
  def question(vote_type, counts, extra = {})
    answers = counts.each_with_index.map do |count, index|
      { "id" => index + 1, "title" => "Answer #{index + 1}", "count" => count }
    end

    { "vote_type" => vote_type, "answers" => answers }.merge(extra)
  end

  it "counts whole percentages of all votes and puts the strongest answer first" do
    figures = Polls::ResultFigures.new(question("unique", [3, 7, 2]))

    expect(figures.rows.map(&:title)).to eq ["Answer 2", "Answer 1", "Answer 3"]
    expect(figures.rows.map(&:share)).to eq [58, 25, 17]
    expect(figures.rows.map(&:lead)).to eq [true, false, false]
    expect(figures.people).to eq 12
  end

  it "counts the share of all points where a question hands out points" do
    figures = Polls::ResultFigures.new(question("multiple_with_weight", [24, 18, 12, 6]), respondents: 12)

    expect(figures.rows.map(&:share)).to eq [40, 30, 20, 10]
    expect(figures.total).to eq 60
    expect(figures.people).to eq 12
  end

  it "counts the share of the people where several answers are allowed" do
    figures = Polls::ResultFigures.new(question("multiple", [8, 6, 3]), respondents: 12)

    expect(figures.rows.map(&:share)).to eq [67, 50, 25]
  end

  it "never shows more than 100 percent" do
    figures = Polls::ResultFigures.new(question("multiple", [9, 2]), respondents: 4)

    expect(figures.people).to eq 9
    expect(figures.rows.first.share).to eq 100
  end

  it "keeps the order of a scale" do
    figures = Polls::ResultFigures.new(question("rating_scale", [1, 4, 2]))

    expect(figures.rows.map(&:title)).to eq ["Answer 1", "Answer 2", "Answer 3"]
    expect(figures.rows.map(&:lead)).to eq [false, true, false]
  end

  it "marks no answer where all have the same votes, and none without votes" do
    expect(Polls::ResultFigures.new(question("unique", [2, 2, 2])).rows.map(&:lead)).to all(be false)
    expect(Polls::ResultFigures.new(question("unique", [0, 0])).rows.map(&:lead)).to all(be false)
    expect(Polls::ResultFigures.new(question("unique", [0, 0])).rows.map(&:share)).to eq [0, 0]
  end

  it "marks the answers that share the lead" do
    expect(Polls::ResultFigures.new(question("unique", [4, 4, 1])).rows.map(&:lead)).to eq [true, true, false]
  end

  it "knows a question that only takes free text" do
    open_question = { "vote_type" => "unique",
                      "answers" => [{ "id" => 1, "title" => "Text", "count" => 2, "open_texts" => [] }] }

    expect(Polls::ResultFigures.new(open_question)).to be_open_only
    expect(Polls::ResultFigures.new(question("unique", [1, 2]))).not_to be_open_only
  end
end

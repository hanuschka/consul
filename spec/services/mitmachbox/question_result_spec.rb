require "rails_helper"

describe Mitmachbox::QuestionResult do
  def option(position, count, attrs = {})
    { "id" => position, "position" => position, "label" => "Option #{position}", "open_answer" => false,
      "count" => count, "count_by_source" => { "device" => count, "web" => 0 } }.merge(attrs.stringify_keys)
  end

  def question(attrs = {})
    { "id" => 1, "position" => 1, "prompt" => "Frage", "question_type" => "single_choice", "required" => true,
      "answered" => 8, "reached" => 8, "open_answer_count" => 0,
      "options" => [option(1, 6), option(2, 2)] }.merge(attrs.stringify_keys)
  end

  def result(attrs = {}, total = 10)
    described_class.new(question(attrs), responses_total: total)
  end

  describe "#percent" do
    it "is the share of the people who answered, rounded" do
      figures = result
      options = question["options"]

      expect(figures.percent(options[0])).to eq(75)
      expect(figures.percent(options[1])).to eq(25)
    end

    it "rounds half up" do
      figures = result("answered" => 8, "options" => [option(1, 1), option(2, 7)])

      expect(figures.percent(option(1, 1))).to eq(13)
    end

    it "is 0 when nobody answered" do
      figures = result("answered" => 0, "options" => [option(1, 0)])

      expect(figures.percent(option(1, 0))).to eq(0)
    end

    it "is an Integer" do
      expect(result.percent(option(1, 6))).to be_an(Integer)
    end
  end

  describe "#average" do
    let(:rating) do
      { "question_type" => "rating", "answered" => 8,
        "options" => [option(1, 0), option(2, 0), option(3, 2), option(4, 2), option(5, 4)] }
    end

    it "weights the counts by position for a rating" do
      expect(result(rating).average).to eq(4.25)
      expect(result(rating).average).to be_a(Float)
    end

    it "uses the position, not the index, when positions have gaps" do
      figures = result("question_type" => "rating", "answered" => 2, "options" => [option(2, 1), option(5, 1)])

      expect(figures.average).to eq(3.5)
    end

    it "is nil when nobody answered" do
      expect(result(rating.merge("answered" => 0)).average).to be_nil
    end

    it "is nil for other types" do
      expect(result.average).to be_nil
      expect(result("question_type" => "multiple_choice").average).to be_nil
    end
  end

  describe "#base and #skipped" do
    it "counts the runs that did not reach the question as skipped" do
      figures = result({ "reached" => 9 }, 10)

      expect(figures.base).to eq(9)
      expect(figures.skipped).to eq(1)
    end

    it "has no skipped runs when all reached the question" do
      figures = result({ "reached" => 10 }, 10)

      expect(figures.base).to eq(10)
      expect(figures.skipped).to eq(0)
    end

    it "never lets the base exceed the total" do
      figures = result({ "reached" => 12 }, 10)

      expect(figures.base).to eq(10)
      expect(figures.skipped).to eq(0)
    end
  end

  describe "#type_key" do
    it "maps the platform's question types" do
      expect(result("question_type" => "single_choice").type_key).to eq(:single)
      expect(result("question_type" => "multiple_choice").type_key).to eq(:multiple)
      expect(result("question_type" => "rating").type_key).to eq(:rating)
    end
  end

  describe "#open_option?" do
    it "is true when an option carries open answers" do
      figures = result("options" => [option(1, 1), option(2, 1, open_answer: true)])

      expect(figures).to be_open_option
    end

    it "is false otherwise" do
      expect(result).not_to be_open_option
    end
  end

  describe "an unknown question type" do
    it "is read like single choice and reports that it is not known" do
      figures = result("question_type" => "ranking")

      expect(figures.type_key).to eq :single
      expect(figures.known_type?).to be false
      expect(figures.average).to be_nil
      expect(figures.percent(question["options"].first)).to eq 75
    end

    it "knows the three types it was built for" do
      %w[single_choice multiple_choice rating].each do |type|
        expect(result("question_type" => type).known_type?).to be true
      end
    end
  end
end

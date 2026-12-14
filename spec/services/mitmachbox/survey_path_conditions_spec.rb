require "rails_helper"

describe Mitmachbox::SurveyPath do
  describe "display conditions" do
    let(:questions) do
      [
        { "id" => 1, "position" => 1, "question_type" => "single_choice",
          "options" => [{ "id" => 11 }, { "id" => 12 }] },
        { "id" => 2, "position" => 2, "question_type" => "single_choice",
          "options" => [{ "id" => 21, "next_question_id" => 4 }, { "id" => 22 }] },
        { "id" => 3, "position" => 3, "question_type" => "single_choice", "options" => [{ "id" => 31 }] },
        { "id" => 4, "position" => 4, "question_type" => "single_choice", "options" => [{ "id" => 41 }],
          "condition" => { "question_id" => 1, "option_ids" => [12] }},
        { "id" => 5, "position" => 5, "question_type" => "single_choice", "options" => [{ "id" => 51 }] }
      ]
    end

    let(:path) { Mitmachbox::SurveyPath.new(questions) }

    it "shows a conditional question when its condition is met" do
      expect(path.reached_question_ids(1 => [12])).to eq([1, 2, 3, 4, 5])
    end

    it "skips it otherwise and shows the questions in between as usual" do
      expect(path.reached_question_ids(1 => [11])).to eq([1, 2, 3, 5])
    end

    it "treats an unanswered source question as not met" do
      expect(path.reached_question_ids({})).to eq([1, 2, 3, 5])
    end

    it "still checks the condition of a question reached by a jump" do
      expect(path.reached_question_ids(1 => [11], 2 => [21])).to eq([1, 2, 5])
      expect(path.reached_question_ids(1 => [12], 2 => [21])).to eq([1, 2, 4, 5])
    end
  end

  describe "#unreachable_target?" do
    let(:questions) do
      [
        { "id" => 1, "position" => 1, "question_type" => "single_choice",
          "options" => [{ "id" => 11, "next_question_id" => 3 }, { "id" => 12, "next_question_id" => 4 },
                        { "id" => 13, "next_question_id" => 4 }, { "id" => 14 }] },
        { "id" => 2, "position" => 2, "question_type" => "single_choice",
          "options" => [{ "id" => 21, "next_question_id" => 4 }, { "id" => 22, "ends_survey" => true }] },
        { "id" => 3, "position" => 3, "question_type" => "single_choice", "options" => [{ "id" => 31 }],
          "condition" => { "question_id" => 2, "option_ids" => [21] }},
        { "id" => 4, "position" => 4, "question_type" => "single_choice", "options" => [{ "id" => 41 }],
          "condition" => { "question_id" => 1, "option_ids" => [12] }}
      ]
    end

    let(:path) { Mitmachbox::SurveyPath.new(questions) }

    def option(id)
      questions.flat_map { |question| question["options"] }.find { |candidate| candidate["id"] == id }
    end

    it "is true for a jump over the question the target's condition depends on" do
      expect(path.unreachable_target?(1, option(11))).to be true
      expect(path.reached_question_ids(1 => [11])).to eq([1])
    end

    it "is true for an answer of the condition's own question that the condition does not name" do
      expect(path.unreachable_target?(1, option(13))).to be true
    end

    it "is false when the answer itself meets the condition" do
      expect(path.unreachable_target?(1, option(12))).to be false
    end

    it "is false when the condition's question lies before the jump" do
      expect(path.unreachable_target?(2, option(21))).to be false
    end

    it "is false for an answer without a follow-up or one that ends the survey" do
      expect(path.unreachable_target?(1, option(14))).to be false
      expect(path.unreachable_target?(2, option(22))).to be false
    end
  end
end

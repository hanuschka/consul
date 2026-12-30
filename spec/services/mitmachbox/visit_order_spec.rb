require "rails_helper"

# The expected values were produced by running the platform's own
# web/src/lib/visitOrder.ts (inVisitOrder, mulberry32) on the same input, so
# these examples pin the port to the platform's public page.
describe Mitmachbox::VisitOrder do
  def option(id, position, extra = {})
    { "id" => id, "position" => position }.merge(extra)
  end

  let(:questions) do
    [
      { "id" => 1, "position" => 1, "options" => [option(10, 1), option(11, 2)] },
      { "id" => 2, "position" => 2, "random_position" => true, "options" => [option(20, 1), option(21, 2)] },
      { "id" => 3, "position" => 3, "random_position" => true, "random_options" => true,
        "options" => [option(30, 1), option(31, 2), option(32, 3),
                      option(33, 4, "open_answer" => true), option(34, 5)] },
      { "id" => 4, "position" => 4, "options" => [option(40, 1)] },
      { "id" => 5, "position" => 5, "random_position" => true, "options" => [option(50, 1)] },
      { "id" => 6, "position" => 6, "random_position" => true, "options" => [option(60, 1)] }
    ]
  end

  def question_ids(ordered)
    ordered.map { |question| question["id"] }
  end

  def option_ids(ordered, question_id)
    ordered.find { |question| question["id"] == question_id }["options"].map { |option| option["id"] }
  end

  describe ".generator" do
    it "yields the same numbers as the platform's mulberry32" do
      next_number = Mitmachbox::VisitOrder.generator(0)

      expect(3.times.map { next_number.call })
        .to eq([0.26642920868471265, 0.0003297457005828619, 0.2232720274478197])
    end

    it "wraps the seed to 32 bits like the platform" do
      next_number = Mitmachbox::VisitOrder.generator(4294967295)

      expect(3.times.map { next_number.call })
        .to eq([0.8964226141106337, 0.189478256739676, 0.7156526781618595])
    end
  end

  describe ".call" do
    {
      0 => [[1, 5, 6, 4, 3, 2], [34, 32, 31, 33, 30]],
      1 => [[1, 5, 3, 4, 6, 2], [31, 30, 32, 33, 34]],
      12345 => [[1, 5, 2, 4, 3, 6], [31, 32, 30, 33, 34]],
      4294967295 => [[1, 5, 3, 4, 2, 6], [30, 31, 32, 33, 34]],
      2026110 => [[1, 5, 2, 4, 3, 6], [32, 30, 34, 33, 31]]
    }.each do |seed, (expected_questions, expected_options)|
      it "deals the same order as the platform's public page for seed #{seed}" do
        ordered = Mitmachbox::VisitOrder.call(questions, seed)

        expect(question_ids(ordered)).to eq(expected_questions)
        expect(option_ids(ordered, 3)).to eq(expected_options)
        expect(option_ids(ordered, 1)).to eq([10, 11])
      end
    end

    it "keeps unmarked questions and the open-answer option in their places" do
      ordered = Mitmachbox::VisitOrder.call(questions, 2026110)

      expect(ordered.index { |question| question["id"] == 1 }).to eq(0)
      expect(ordered.index { |question| question["id"] == 4 }).to eq(3)
      expect(option_ids(ordered, 3)[3]).to eq(33)
    end

    it "rewrites the positions, so SurveyPath walks the dealt order" do
      ordered = Mitmachbox::VisitOrder.call(questions, 12345)
      path = Mitmachbox::SurveyPath.new(ordered)

      expect(path.reached_question_ids({})).to eq([1, 5, 2, 4, 3, 6])
      expect(ordered.map { |question| question["position"] }).to eq([1, 2, 3, 4, 5, 6])
    end

    it "does not touch the cached input" do
      Mitmachbox::VisitOrder.call(questions, 12345)

      expect(question_ids(questions)).to eq([1, 2, 3, 4, 5, 6])
      expect(questions[4]["position"]).to eq(5)
      expect(questions[2]["options"].map { |option| option["position"] }).to eq([1, 2, 3, 4, 5])
    end

    it "leaves a survey without random order as it is" do
      plain = questions.map { |question| question.except("random_position", "random_options") }

      expect(Mitmachbox::VisitOrder.call(plain, 12345)).to eq(plain)
    end
  end

  describe ".apply" do
    let(:survey) { { "version_id" => 42, "questions" => questions } }

    it "keeps one seed per survey version in the session, so a reload keeps the order" do
      session = {}
      allow(Mitmachbox::VisitOrder).to receive(:new_seed).and_return(12345, 1)

      first = Mitmachbox::VisitOrder.apply(survey, session)
      again = Mitmachbox::VisitOrder.apply(survey, session)

      expect(question_ids(first["questions"])).to eq([1, 5, 2, 4, 3, 6])
      expect(question_ids(again["questions"])).to eq([1, 5, 2, 4, 3, 6])
      expect(session[:mitmachbox_order_seeds]).to eq("42" => 12345)
    end

    it "writes nothing into the session for a survey without random order" do
      session = {}
      plain = survey.merge("questions" => questions.map { |q| q.except("random_position", "random_options") })

      expect(Mitmachbox::VisitOrder.apply(plain, session)).to eq(plain)
      expect(session).to be_empty
    end
  end
end

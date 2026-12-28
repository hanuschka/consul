require "rails_helper"

describe Poll::Answer do
  let(:poll) { create(:poll) }
  let(:author) { create(:user) }
  let(:option_question) { create(:poll_question, poll: poll) }
  let(:map_question) { create(:poll_question, :map_points, poll: poll) }

  describe "map_points? delegation" do
    it "reports false for an option question" do
      expect(option_question.answers.new.map_points?).to be false
    end

    it "reports true for a map question" do
      expect(map_question.answers.new.map_points?).to be true
    end

    it "is nil-safe when the answer has no question yet" do
      expect(Poll::Answer.new.map_points?).to be_nil
      expect(Poll::Answer.new).not_to be_valid
    end
  end

  describe "the option validations" do
    it "requires the answer to be one of the question's options" do
      create(:poll_question_answer, question: option_question, title: "Bench")

      expect(option_question.answers.new(author: author, answer: "Bench")).to be_valid
      expect(option_question.answers.new(author: author, answer: "Fountain")).not_to be_valid
    end

    it "does not apply to a map question, which has no options" do
      answer = map_question.answers.new(author: author)

      expect(answer).to be_valid
      expect(answer.answer).to be_nil
    end
  end

  describe "#save_and_record_voter_participation" do
    it "records the author as a voter of the poll" do
      answer = map_question.answers.new(author: author)

      expect { answer.save_and_record_voter_participation }
        .to change { Poll::Voter.where(poll: poll, user: author).count }.by(1)
    end
  end

  describe "map points" do
    let(:answer) do
      map_question.answers.new(author: author).tap(&:save_and_record_voter_participation)
    end

    it "keeps them alongside the answer" do
      answer.map_points.create!(latitude: 50.9, longitude: 7.1)

      expect(answer.reload.map_points.count).to eq(1)
    end

    it "is destroyed with them when the answer is destroyed" do
      point = answer.map_points.create!(latitude: 50.9, longitude: 7.1)

      answer.destroy!

      expect(Poll::Answer::MapPoint.where(id: point.id)).not_to exist
    end

    # Poll#go_live! purges answers with delete_all, which skips Rails callbacks,
    # so the cascade has to come from the foreign key.
    it "is removed by the database when answers are purged without callbacks" do
      point = answer.map_points.create!(latitude: 50.9, longitude: 7.1)

      Poll::Answer.where(id: answer.id).delete_all

      expect(Poll::Answer::MapPoint.where(id: point.id)).not_to exist
    end
  end

  describe "the vote limit" do
    let(:question) do
      create(:poll_question, poll: poll, votation_type: VotationType.new(vote_type: :multiple, max_votes: 2))
    end
    let!(:options) { create_list(:poll_question_answer, 3, question: question) }

    def answer_with(option)
      question.answers.new(author: author, question_answer: option, answer: option.title, answer_weight: 1)
    end

    it "refuses a vote over the limit with a message instead of raising" do
      options.first(2).each { |option| answer_with(option).save! }
      third = answer_with(options.last)

      expect(third).not_to be_valid
      expect(third.errors[:base]).to eq [I18n.t("poll_answers.max_votes_exceeded")]
      expect { third.save_and_record_voter_participation }.to raise_error(ActiveRecord::RecordInvalid)
      expect(question.answers.where(author: author).count).to eq 2
    end
  end

  describe "the weight of a vote" do
    def answer_to(question, weight)
      option = question.question_answers.first || create(:poll_question_answer, question: question)
      question.answers.new(author: author, question_answer: option, answer_weight: weight)
    end

    %i[unique rating_scale multiple].each do |vote_type|
      it "is always one in a #{vote_type} question" do
        question = create(:poll_question, poll: poll,
                                          votation_type: VotationType.new(vote_type: vote_type, max_votes: 5))

        [1000, -1000, 0, nil].each do |weight|
          answer = answer_to(question, weight)

          expect(answer).to be_valid
          expect(answer.answer_weight).to eq 1
        end
      end
    end

    it "is always one in a question without a votation type" do
      option_question.votation_type.destroy!
      answer = answer_to(option_question.reload, 1000)

      expect(answer).to be_valid
      expect(answer.answer_weight).to eq 1
    end

    it "is a whole number between zero and the points left in a question with points" do
      votation_type = VotationType.new(vote_type: :multiple_with_weight, max_votes: 5,
                                       max_votes_per_answer: 3)
      question = create(:poll_question, poll: poll, votation_type: votation_type)

      [0, 1, 3, "2"].each { |weight| expect(answer_to(question, weight)).to be_valid }
      [4, -1, "2.5", "many", nil].each { |weight| expect(answer_to(question, weight)).not_to be_valid }
    end
  end

  describe "matrix votes" do
    let(:matrix) do
      create(:poll_question, :matrix, poll: poll,
                                      votation_type: VotationType.new(vote_type: :matrix, max_votes: 2))
    end
    let!(:first_row) { create(:poll_question_row, question: matrix, given_order: 1) }
    let!(:second_row) { create(:poll_question_row, question: matrix, given_order: 2) }
    let!(:options) do
      %w[Often Sometimes Never].each_with_index.map do |title, index|
        create(:poll_question_answer, question: matrix, title: title, given_order: index + 1)
      end
    end

    def vote(row, option)
      matrix.answers.new(author: author, row: row, question_answer: option)
    end

    it "requires a row" do
      expect(vote(nil, options.first)).not_to be_valid
    end

    it "refuses a row of another question" do
      other_row = create(:poll_question_row)

      expect(vote(other_row, options.first)).not_to be_valid
    end

    it "refuses a row on a question that is not a matrix" do
      create(:poll_question_answer, question: option_question, title: "Bench")

      expect(option_question.answers.new(author: author, answer: "Bench", row: first_row)).not_to be_valid
    end

    it "limits the answers per row and leaves the other rows alone" do
      vote(first_row, options[0]).save!
      vote(first_row, options[1]).save!

      expect(vote(first_row, options[2])).not_to be_valid
      expect(vote(second_row, options[2])).to be_valid
    end

    it "counts every answer as one vote" do
      answer = vote(first_row, options[0]).tap { |new_answer| new_answer.answer_weight = 1000 }

      expect(answer).to be_valid
      expect(answer.answer_weight).to eq 1
    end

    it "refuses the same answer twice in a row at the database" do
      vote(first_row, options[0]).save!

      expect { vote(first_row, options[0]).save!(validate: false) }
        .to raise_error(ActiveRecord::RecordNotUnique)
    end
  end
end

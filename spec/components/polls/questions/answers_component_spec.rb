require "rails_helper"

describe Polls::Questions::AnswersComponent, type: :component do
  def answers_class(**attributes)
    question = build(:poll_question, **attributes)

    described_class.new(question).poll_question_answers_class.split
  end

  it "adds the column layout to a single choice question with the option set" do
    expect(answers_class(answers_in_columns: true)).to include("regular", "answers-in-columns")
  end

  it "keeps the stacked layout when the option is off" do
    expect(answers_class(answers_in_columns: false)).to include("regular")
    expect(answers_class(answers_in_columns: false)).not_to include("answers-in-columns")
  end

  it "keeps the image layout when the answers show images" do
    classes = answers_class(answers_in_columns: true, show_images: true)

    expect(classes).to include("regular-with-images")
    expect(classes).not_to include("answers-in-columns")
  end

  it "keeps the rating scale layout" do
    classes = answers_class(answers_in_columns: true,
                            votation_type: VotationType.new(vote_type: :rating_scale))

    expect(classes).to include("rating-scale")
    expect(classes).not_to include("answers-in-columns")
  end
end

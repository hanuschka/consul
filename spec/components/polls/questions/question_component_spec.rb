require "rails_helper"

describe Polls::Questions::QuestionComponent do
  let(:poll) { create(:poll) }

  # The stylesheet gives the top padding to .poll-question--title only, so a
  # heading written into the intro must not carry that class.
  it "marks only the question title as title, not a heading in the intro" do
    question = create(:poll_question, poll: poll, title: "Which department?",
                                      intro: "<h3>Inventory</h3><p>Some context.</p>")

    render_inline Polls::Questions::QuestionComponent.new(question: question)

    expect(page).to have_css "h3.poll-question--title", text: "Which department?"
    expect(page).to have_css ".poll-question--intro h3", text: "Inventory"
    expect(page).not_to have_css ".poll-question--intro .poll-question--title"
    expect(page).to have_css "h3.poll-question--title", count: 1
  end
end

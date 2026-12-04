require "rails_helper"

describe "Answering a poll in a voting phase", type: :system do
  let(:user) { create(:user) }
  let(:phase) { create(:voting_phase, active: true) }
  let(:poll) { phase.poll.tap { |poll| poll.update!(live: true) } }
  let(:question) { create(:poll_question, poll: poll) }
  let!(:yes) { create(:poll_question_answer, question: question, title: "Yes") }
  let!(:no) { create(:poll_question_answer, question: question, title: "No") }

  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before { login_as(user) }

  it "counts the vote, shows it as given and withdraws it on a second click" do
    visit poll_path(poll.id)

    within("#poll_question_#{question.id}") { click_button "Yes" }

    expect(page).to have_css("#poll_question_#{question.id}_answers .js-question-answered")
    expect(page).to have_css(".answer-counted", text: I18n.t("custom.polls.show.vote_counted"), visible: :all)
    expect(Poll::Answer.find_by!(question: question, author: user).answer).to eq "Yes"
    expect(Poll::Voter.where(poll: poll, user: user)).to exist

    within("#poll_question_#{question.id}") { find("button[aria-pressed=true]").click }

    expect(page).to have_no_css("#poll_question_#{question.id}_answers .js-question-answered")
    expect(page).to have_css(".answer-counted", text: I18n.t("custom.polls.show.vote_uncounted"), visible: :all)
    expect(Poll::Answer.where(question: question, author: user)).to be_empty
  end
end

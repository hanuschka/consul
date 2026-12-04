require "rails_helper"

describe Polls::ProgressComponent, type: :component do
  let(:poll) { create(:poll) }
  let(:user) { create(:user) }
  let!(:first) { create(:poll_question, poll: poll, given_order: 1, answer_mandatory: true, title: "First") }
  let!(:second) { create(:poll_question, poll: poll, given_order: 2, answer_mandatory: true, title: "Second") }
  let!(:free) { create(:poll_question, poll: poll, given_order: 3, title: "Free") }
  let!(:option) { create(:poll_question_answer, question: first) }

  before do
    create(:poll_question_answer, question: second)
    create(:poll_question_answer, question: free)
  end

  it "lists the mandatory questions as a checklist, each open" do
    render_inline(described_class.new(poll: poll, user: user))

    expect(page).to have_css(".dt-poll-progress--open-title",
                             text: I18n.t("custom.polls.detail.progress.open", count: 2))
    expect(page).to have_css(".dt-poll-progress--open.dt-checklist-host ul.dt-checklist-list li.dt-open", count: 2)
    expect(page).to have_css("li.dt-open a.js-poll-open-link[href='#poll_question_#{first.id}']", text: "First")
    expect(page).to have_css("li.dt-open .dt-checklist-mark[aria-hidden='true']", count: 2)
    expect(page).not_to have_css(".dt-poll-progress--open li", text: "Free")
  end

  it "ticks a mandatory question once it is answered and keeps it in the list" do
    Poll::Answer.create!(question: first, author: user, answer: option.title, question_answer: option)

    render_inline(described_class.new(poll: poll, user: user))

    expect(page).to have_css(".dt-poll-progress--open-title",
                             text: I18n.t("custom.polls.detail.progress.open", count: 1))
    expect(page).to have_css("li.dt-done a[href='#poll_question_#{first.id}']",
                             text: I18n.t("custom.polls.detail.progress.state_done").strip)
    expect(page).to have_css("li.dt-open a[href='#poll_question_#{second.id}']",
                             text: I18n.t("custom.polls.detail.progress.state_open").strip)
  end

  it "says so when none is open" do
    second.update!(answer_mandatory: false)
    Poll::Answer.create!(question: first, author: user, answer: option.title, question_answer: option)

    render_inline(described_class.new(poll: poll, user: user))

    expect(page).to have_css(".dt-poll-progress--open.-complete .dt-poll-progress--open-title",
                             text: I18n.t("custom.polls.detail.progress.open_none"))
    expect(page).to have_css(".dt-poll-progress--open li.dt-done", count: 1)
  end

  it "lists only the open ones where a poll has many mandatory questions" do
    6.times do |index|
      question = create(:poll_question, poll: poll, given_order: 10 + index, answer_mandatory: true)
      create(:poll_question_answer, question: question)
    end
    Poll::Answer.create!(question: first, author: user, answer: option.title, question_answer: option)

    render_inline(described_class.new(poll: poll, user: user))

    expect(page).not_to have_css(".dt-poll-progress--open li.dt-done")
    expect(page).to have_css(".dt-poll-progress--open li.dt-open", count: 6)
    expect(page).to have_css(".dt-poll-progress--open-more",
                             text: I18n.t("custom.polls.detail.progress.open_more", count: 1))
  end

  it "leaves the list out of the bar of a phone" do
    render_inline(described_class.new(poll: poll, user: user, compact: true))

    expect(page).not_to have_css(".dt-poll-progress--open")
  end
end

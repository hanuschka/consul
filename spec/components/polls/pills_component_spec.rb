require "rails_helper"

describe Polls::PillsComponent, type: :component do
  let(:poll) { create(:poll) }
  let(:phase) { poll.projekt_phase }

  before { phase.update!(start_date: 10.days.ago, end_date: 5.days.from_now) }

  it "draws its pills with the shared pills of the cards and sheets" do
    render_inline Polls::PillsComponent.new(poll: poll, question_count: 3)

    expect(page).to have_css ".resource-item--pills .resource-item--pill", count: 2
    expect(page).to have_css ".resource-item--pill i.fa-clock"
    expect(page).not_to have_css ".dt-poll-pill"
  end

  it "leaves the number of questions out where the page does not hand it in" do
    render_inline Polls::PillsComponent.new(poll: poll)

    expect(page).to have_css ".resource-item--pill", count: 1
  end

  it "says without a clock that a poll is over" do
    phase.update!(start_date: 10.days.ago, end_date: 2.days.ago)

    render_inline Polls::PillsComponent.new(poll: poll)

    expect(page).to have_css ".resource-item--pill", count: 1
    expect(page).not_to have_css ".resource-item--pill i"
  end
end

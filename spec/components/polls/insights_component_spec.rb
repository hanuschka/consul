require "rails_helper"

describe Polls::InsightsComponent, type: :component do
  let(:poll) { create(:poll) }

  def sign_in_as(user)
    allow(vc_test_controller).to receive(:current_user).and_return(user)
  end

  before { poll.projekt_phase.update!(active: true, start_date: 2.days.ago, end_date: 5.days.from_now) }

  it "leads with the poll itself and marks it on the poll page" do
    sign_in_as(create(:administrator).user)

    render_inline(described_class.new(poll: poll, current: "vote"))

    expect(page).to have_css(".dt-poll-insights--links li:first-child a.-current[aria-current='page']" \
                             "[href='/polls/#{poll.id}']",
                             text: I18n.t("custom.polls.detail.insights.vote"))
    expect(page).to have_css("a.dt-poll-insights--link:not(.-current)[href='/polls/#{poll.id}/stats']")
  end

  it "leaves the tile of the poll out where it would stand alone" do
    sign_in_as(create(:user))

    render_inline(described_class.new(poll: poll, current: "vote"))

    expect(page).not_to have_css(".dt-poll-insights--link")
  end

  it "marks the AI evaluation not yet public so that the user view leaves it out" do
    allow(Ai::Settings).to receive(:ai_available?).and_return(true)
    sign_in_as(create(:administrator).user)

    render_inline(described_class.new(poll: poll, current: "vote"))

    expect(page).to have_css("a[href='/polls/#{poll.id}/ai_analysis'] "                              ".dt-poll-insights--flag.-hidden-from-public.js-studio-hide-on-preview")
  end
end

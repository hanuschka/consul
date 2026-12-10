require "rails_helper"

describe Polls::ManageComponent, type: :component do
  let(:poll) { create(:poll) }
  let(:phase) { poll.projekt_phase }

  def sign_in_as(user)
    allow(vc_test_controller).to receive(:current_user).and_return(user)
  end

  before { phase.update!(active: true, start_date: 2.days.ago, end_date: 5.days.from_now) }

  it "shows nothing to a citizen" do
    sign_in_as(create(:user))

    render_inline(described_class.new(poll: poll, current: "results"))

    expect(page).not_to have_css(".dt-poll-manage")
  end

  it "shows nothing on the poll page itself" do
    sign_in_as(create(:administrator).user)

    render_inline(described_class.new(poll: poll, current: nil))

    expect(page).not_to have_css(".dt-poll-manage")
  end

  it "gives an administrator the switch of the statistics, without downloads" do
    sign_in_as(create(:administrator).user)

    render_inline(described_class.new(poll: poll, current: "stats"))

    expect(page).to have_css(".footer-evaluation-tab-toggle[data-tab='poll_stats']" \
                             "[data-phase-id='#{phase.id}'][data-toggle-url]", count: 1)
    expect(page).to have_css("custom-switch[input-class='js-footer-evaluation-tab-toggle-input']" \
                             "[label='#{I18n.t("custom.polls.detail.manage.public.stats")}']")
    expect(page).not_to have_css(".dt-poll-manage--download")
  end

  it "gives an administrator the switch and the downloads of the standing so far" do
    sign_in_as(create(:administrator).user)

    render_inline(described_class.new(poll: poll, current: "results"))

    expect(page).to have_css(".footer-evaluation-tab-toggle[data-tab='stats']", count: 1)
    expect(page).to have_css("custom-switch[label='#{I18n.t("custom.polls.detail.manage.public.interim")}']")
    expect(page).to have_css("a.dt-poll-manage--download[href='/polls/#{poll.id}/csv_answers_votes.csv']",
                             text: I18n.t("custom.polls.detail.manage.downloads.votes"))
    expect(page).to have_css("a.dt-poll-manage--download", count: 2)
  end
end

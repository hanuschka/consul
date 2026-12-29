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

  it "shows nothing to a visitor" do
    sign_in_as(nil)

    render_inline(described_class.new(poll: poll, current: "vote"))

    expect(page).not_to have_css(".dt-poll-manage")
  end

  it "gives an administrator on the poll page itself only the way into editing the poll" do
    sign_in_as(create(:administrator).user)

    render_inline(described_class.new(poll: poll, current: "vote"))

    expect(page).to have_css(".dt-poll-manage.js-studio-hide-on-preview h2",
                             text: I18n.t("custom.polls.detail.manage.title"))
    expect(page).to have_link(I18n.t("custom.polls.detail.manage.edit"),
                              href: "/adm/projekts/phases/#{phase.id}/poll_questions")
    expect(page).not_to have_css(".footer-evaluation-tab-toggle")
    expect(page).not_to have_css(".dt-poll-manage--download")
  end

  it "gives a project manager who may manage the project the way into editing the poll" do
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, :manage, projekt_manager: manager, projekt: phase.projekt)
    sign_in_as(manager.user)

    render_inline(described_class.new(poll: poll, current: "ai"))

    expect(page).to have_link(I18n.t("custom.polls.detail.manage.edit"),
                              href: "/adm/projekts/phases/#{phase.id}/poll_questions")
  end

  it "shows nothing to a project manager without the right to manage the project" do
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, :moderate, projekt_manager: manager, projekt: phase.projekt)
    sign_in_as(manager.user)

    render_inline(described_class.new(poll: poll, current: "vote"))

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
    expect(page).to have_css("h2 + .dt-poll-manage--part a.dt-poll-manage--link",
                             text: I18n.t("custom.polls.detail.manage.edit"))
  end
end

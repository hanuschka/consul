require "rails_helper"

# The dashboard an author has for an entry: every page starts with the same head (the way
# back, the heading, one row that names the entry). The start page shows three numbers and
# the chart, beside them the ways on as rows of a card; the lists of the notifications and
# of the polls carry what the author may do with a row.
describe "The dashboard of the author of a proposal", type: :request do
  let(:author) { create(:user, :verified, username: "Anna Example") }
  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
      phase.projekt.update!(activated: true)
    end
  end
  let(:proposal) do
    create(:proposal, title: "Shade at the playground", author: author, projekt_phase: projekt_phase,
                      published_at: 3.days.ago)
  end

  before { login_as(author) }

  def setting(key, value = "active")
    projekt_phase.settings.find_or_initialize_by(key: key).update!(value: value)
  end

  def notification(title: "Meeting on site", created_at: 1.day.ago)
    ProposalNotification.new(title: title, body: "<p>We meet at ten.</p>", author: author,
                             proposal: proposal).tap do |record|
      record.save!(validate: false)
      record.update_columns(created_at: created_at)
    end
  end

  def author_poll(starts_at: 2.days.from_now, ends_at: 9.days.from_now)
    Poll.new(name: "Which trees?", starts_at: starts_at, ends_at: ends_at, related: proposal,
             author: author, projekt_phase: projekt_phase).tap { |poll| poll.save!(validate: false) }
  end

  def main(path)
    get path

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body).find("main.proposal-dashboard")
  end

  describe "the start page" do
    it "opens with the head and names the entry in one row that leads to it" do
      page = main(proposal_dashboard_path(proposal))

      expect(page).to have_css("h1", text: I18n.t("custom.proposals.dashboard.show.title"), count: 1)
      expect(page).to have_css("a.back", text: I18n.t("custom.proposals.dashboard.back_to_entry"))
      expect(page).to have_css("a.dt-dashboard-entry[href='#{proposal_path(proposal)}']",
                               text: "Shade at the playground")
    end

    it "sets the head above both columns, the row of the entry opens the main column" do
      page = main(proposal_dashboard_path(proposal))

      expect(page).to have_css("> .dt-dashboard-head.-plain + .flex-layout")
      expect(page).to have_no_css(".dt-dashboard-head .dt-dashboard-entry")
      expect(page).to have_css(".flex-layout > .main-column > a.dt-dashboard-entry:first-child", count: 1)
    end

    it "shows the numbers above the chart, the support without a goal where the phase asks for none" do
      page = main(proposal_dashboard_path(proposal))

      expect(page).to have_css(".dt-dashboard-figures dl .dt-dashboard-figure.-supports strong", text: "0")
      expect(page).to have_css(".dt-dashboard-figure", text: I18n.t("custom.proposals.dashboard.figures.days_online", count: 3))
      expect(page).to have_no_css("[role=progressbar]")
      expect(page).to have_css(".dt-dashboard-figures ~ section.proposals-dashboard-progress-chart #proposal-graph")
    end

    it "shows the goal with a bar where the phase asks for a quorum" do
      setting("feature.resource.quorum_for_proposals")
      setting("option.resource.votes_for_proposal_success", "40")

      page = main(proposal_dashboard_path(proposal))

      expect(page).to have_css(".dt-dashboard-figure.-supports",
                               text: I18n.t("custom.proposals.dashboard.figures.of", needed: 40))
      expect(page).to have_css(".dt-dashboard-figure.-supports [role=progressbar][aria-valuemax='40'][aria-valuenow='0']")
    end

    it "offers the three spans of the chart as a switch and marks the one in use" do
      page = main(progress_proposal_dashboard_path(proposal, group_by: "week"))

      switch = page.find(".proposals-dashboard-progress-chart--links[role=group]")
      expect(switch).to have_css("a", count: 3)
      expect(switch).to have_css("a[aria-current='true']", count: 1)
      expect(switch.find("a[aria-current='true']")[:href]).to include("group_by=week")
    end

    it "lists the ways on as rows of a card and leaves the notifications out while there is nothing to them" do
      page = main(proposal_dashboard_path(proposal))

      card = page.find("aside.sidebar .dt-detail-card", text: I18n.t("custom.proposals.dashboard.show.tools"))
      expect(card).to have_css("a[href='#{proposal_dashboard_polls_path(proposal)}']")
      expect(card).to have_css("a[href='#{proposal_dashbord_campaign_path(proposal)}']")
      expect(card).to have_no_css("a[href='#{messages_proposal_dashboard_path(proposal)}']")
    end

    it "offers the notifications where the phase lets the author send or something was sent" do
      notification

      page = main(proposal_dashboard_path(proposal))

      expect(page).to have_css("a[href='#{messages_proposal_dashboard_path(proposal)}'] .dt-detail-row--count", text: "1")

      ProposalNotification.where(proposal: proposal).destroy_all
      setting("feature.resource.enable_proposal_notifications_tab")

      page = main(proposal_dashboard_path(proposal))

      expect(page).to have_css("a[href='#{messages_proposal_dashboard_path(proposal)}']")
      expect(page).to have_no_css(".dt-detail-row--count", text: "0")
    end

    it "is for the author only" do
      login_as(create(:user, :verified))

      get proposal_dashboard_path(proposal)

      expect(response).not_to have_http_status(:ok)
    end

    it "keeps the old look where the new design is off" do
      allow(Setting).to receive(:new_design_enabled?).and_return(false)

      get proposal_dashboard_path(proposal)

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include("dt-dashboard-entry")
    end
  end

  describe "the notifications" do
    it "shows the card of the empty list and no button while the phase lets nobody send" do
      page = main(messages_proposal_dashboard_path(proposal))

      expect(page).to have_css("a.back", text: I18n.t("custom.proposals.dashboard.back_to_dashboard"))
      expect(page).to have_css(".dt-dashboard-listhead h2")
      expect(page).to have_content(I18n.t("custom.proposals.dashboard.notifications.empty_closed"))
      expect(page).to have_no_css(".dt-dashboard-listhead a.button")
    end

    it "puts the button beside the heading of the list where the author may send" do
      setting("feature.resource.enable_proposal_notifications_tab")

      page = main(messages_proposal_dashboard_path(proposal))

      expect(page).to have_css(".dt-dashboard-listhead a.button[href='#{new_proposal_notification_path(proposal_id: proposal.id)}']")
    end

    it "lists what was sent with the actions that name the row" do
      sent = notification

      page = main(messages_proposal_dashboard_path(proposal))

      row = page.find("#proposal_notification_#{sent.id}")
      expect(row).to have_css("h3", text: "Meeting on site")
      expect(row).to have_css("a.common-notification-action[href='#{edit_proposal_notification_path(sent)}'] .show-for-sr",
                              text: "Meeting on site")
      expect(row).to have_css("form[action='#{proposal_notification_path(sent)}'] button.common-notification-action.-danger")
    end

    it "shows both forms as a card with visible labels" do
      sent = notification

      [new_proposal_notification_path(proposal_id: proposal.id), edit_proposal_notification_path(sent)].each do |path|
        page = main(path)

        expect(page).to have_css("a.back", text: I18n.t("custom.proposals.dashboard.back_to_notifications"))
        expect(page).to have_css(".main-content-card form label[for=proposal_notification_title]")
        expect(page).to have_css(".main-content-card form label[for=proposal_notification_body]")
      end
    end

    it "names both forms in the browser tab" do
      sent = notification

      { new_proposal_notification_path(proposal_id: proposal.id) => "new",
        edit_proposal_notification_path(sent) => "edit" }.each do |path, key|
        get path

        title = Nokogiri::HTML(response.body).at("head title").text
        expect(title).to start_with I18n.t("custom.proposals.dashboard.notifications.#{key}.title")
      end
    end

    it "lets the author correct a notification right after sending it" do
      sent = notification(created_at: 1.hour.ago)

      patch proposal_notification_path(sent), params: { proposal_notification: { title: "Meeting at the gate" } }

      expect(response).to redirect_to(messages_proposal_dashboard_path(proposal))
      expect(sent.reload.title).to eq "Meeting at the gate"
    end

    it "comes back to the edit page with the errors" do
      sent = notification

      patch proposal_notification_path(sent), params: { proposal_notification: { title: "" } }

      expect(response).to have_http_status(:ok)
      page = Capybara.string(response.body).find("main.proposal-dashboard")
      expect(page).to have_css("h1", text: I18n.t("custom.proposals.dashboard.notifications.edit.title"))
      expect(sent.reload.title).to eq "Meeting on site"
    end

    it "still holds the pause between two notifications for a new one" do
      notification(created_at: 1.hour.ago)

      expect do
        post proposal_notifications_path,
             params: { proposal_notification: { title: "Again", body: "So soon", proposal_id: proposal.id } }
      end.not_to change(ProposalNotification, :count)
    end
  end

  describe "the polls" do
    it "shows the card of the empty list and the button beside the heading" do
      page = main(proposal_dashboard_polls_path(proposal))

      expect(page).to have_css(".dt-dashboard-listhead a.button[href='#{new_proposal_dashboard_poll_path(proposal)}']")
      expect(page).to have_content(I18n.t("custom.proposals.dashboard.polls.empty_title"))
      expect(page).to have_no_css("aside.sidebar")
    end

    it "lists a poll with its own dates and what the author may do with it" do
      poll = author_poll

      page = main(proposal_dashboard_polls_path(proposal))

      row = page.find("li#poll_#{poll.id}")
      expect(row).to have_css("h3 a[href='#{proposal_poll_path(proposal, poll)}']", text: "Which trees?")
      expect(row).to have_css(".dt-dashboard-poll--period", text: I18n.l(poll.starts_at, format: :date_only))
      expect(row).to have_css("a.dt-dashboard-action[href='#{edit_proposal_dashboard_poll_path(proposal, poll)}']")
      expect(row).to have_css("form[action='#{proposal_dashboard_poll_path(proposal, poll)}'] button.dt-dashboard-action.-danger")

      box = row.find("input[type=checkbox][name='poll[results_enabled]']")
      expect(row).to have_css("label[for='#{box[:id]}']", text: I18n.t("custom.proposals.dashboard.polls.results_public"))
    end

    it "leads to the results once a poll has started" do
      poll = author_poll(starts_at: 2.days.ago)

      page = main(proposal_dashboard_polls_path(proposal))

      row = page.find("li#poll_#{poll.id}")
      expect(row).to have_css("a.dt-dashboard-action[href='#{results_proposal_poll_path(proposal, poll)}']")
      expect(row).to have_no_css("a[href='#{edit_proposal_dashboard_poll_path(proposal, poll)}']")
    end

    it "labels the dates of the form" do
      poll = author_poll

      [new_proposal_dashboard_poll_path(proposal), edit_proposal_dashboard_poll_path(proposal, poll)].each do |path|
        page = main(path)

        expect(page).to have_css("a.back", text: I18n.t("custom.proposals.dashboard.back_to_polls"))
        expect(page).to have_css(".main-content-card form label[for=poll_starts_at]")
        expect(page).to have_css(".main-content-card form label[for=poll_ends_at]")
        expect(page).to have_css(".main-content-card form label[for=poll_name]")
      end
    end

    it "saves a poll with a question: a question of an author takes one answer" do
      expect do
        post proposal_dashboard_polls_path(proposal), params: { poll: {
          name: "Where to put the bench?", starts_at: 2.days.from_now.to_date, ends_at: 9.days.from_now.to_date,
          questions_attributes: { "0" => { title: "Which place?", author_id: author.id, proposal_id: proposal.id } }
        }}
      end.to change(Poll, :count).by(1)

      expect(response).to redirect_to(proposal_dashboard_polls_path(proposal))

      poll = Poll.last
      expect(poll.projekt_phase).to eq projekt_phase
      expect(poll.questions.first.votation_type.vote_type).to eq "unique"
    end

    it "makes the results public with the box of the row" do
      poll = author_poll

      patch proposal_dashboard_poll_path(proposal, poll), params: { poll: { results_enabled: "1" }}, as: :json

      expect(response).to have_http_status(:no_content)
      expect(poll.reload.results_enabled).to be true
    end

    it "keeps the old look where the new design is off" do
      allow(Setting).to receive(:new_design_enabled?).and_return(false)
      author_poll

      get proposal_dashboard_polls_path(proposal)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("poll-card")
    end
  end

  describe "the old look" do
    before { allow(Setting).to receive(:new_design_enabled?).and_return(false) }

    # The page of the material has no template of the old look and never had one.
    it "still renders every page of the dashboard that has one" do
      sent = notification
      poll = author_poll

      [messages_proposal_dashboard_path(proposal),
       new_proposal_dashboard_poll_path(proposal), edit_proposal_dashboard_poll_path(proposal, poll),
       new_proposal_notification_path(proposal_id: proposal.id), edit_proposal_notification_path(sent)].each do |path|
        get path

        expect(response).to have_http_status(:ok), "#{path} answered #{response.status}"
        expect(response.body).not_to include("dt-dashboard-head")
      end
    end
  end

  describe "the material" do
    it "offers the poster and the mail as two rows with one button each" do
      page = main(proposal_dashbord_campaign_path(proposal))

      expect(page).to have_css("ul.dt-dashboard-materials > li", count: 2)
      expect(page).to have_css("li a.button[href$='poster.pdf']")
      expect(page).to have_css("li form button")
      expect(page).to have_no_css("img")
    end

    it "comes back to the material after the mail was sent" do
      post "/proposals/#{proposal.to_param}/dashboard/mailing"

      expect(response).to redirect_to(proposal_dashbord_campaign_path(proposal))
    end
  end
end

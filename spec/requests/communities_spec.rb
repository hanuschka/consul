require "rails_helper"

# The working group (Arbeitskreis) of an entry: on the page of the entry one card with one
# row leads to it. Its own page lists the topics as rows of one card, beside them who takes
# part. A topic carries its title as the heading of the page, its text and its comments;
# beside it what its author and the administration may do with it.
describe "The working group of an entry", type: :request do
  let(:author) { create(:user, :verified, username: "Anna Example") }
  let(:member) { create(:user, :verified, username: "Paula Sample") }
  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
      phase.projekt.update!(activated: true)
      phase.settings.find_or_initialize_by(key: "feature.resource.show_community_button_in_proposal_sidebar")
           .update!(value: "active")
    end
  end
  let(:proposal) do
    create(:proposal, title: "Shade at the playground", author: author, projekt_phase: projekt_phase,
                      published_at: 3.days.ago)
  end
  let(:community) { proposal.community }

  before do
    Setting["feature.community"] = true
    login_as(member)
  end

  def topic(title: "Which trees fit?", by: author, description: "Lime, maple or hornbeam?", created_at: 1.day.ago)
    Topic.create!(community: community, author: by, title: title, description: description).tap do |record|
      record.update_columns(created_at: created_at)
    end
  end

  def comment_on(record, by: member)
    create(:comment, commentable: record, user: by)
    record.reload
  end

  def main(path)
    get path

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body).find("main.dt-community")
  end

  def proposal_page
    get proposal_path(proposal)

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body).find("main")
  end

  describe "the page of the entry" do
    it "leads to the topics with one row of one card and lists no topic itself" do
      listed = topic
      topic(title: "Who waters the trees?")

      page = proposal_page

      card = page.find("aside section.dt-detail-community")
      expect(card).to have_css("h2", text: I18n.t("custom.community.card.title"))
      expect(card).to have_css("p", text: I18n.t("custom.community.card.text"))
      expect(card).to have_css("a.dt-detail-row", count: 1)
      row = card.find("a.dt-detail-row[href='#{community_path(community)}']")
      expect(row).to have_css(".dt-detail-row--text", text: I18n.t("custom.community.card.topics"))
      expect(row).to have_css(".dt-detail-row--count", text: "2")
      expect(page).to have_no_content(listed.title)
      expect(page).to have_no_css(".dt-topic-rows")
    end

    it "invites whoever may take part to bring in the first topic" do
      page = proposal_page

      row = page.find("aside section.dt-detail-community a.dt-detail-row")
      expect(row[:href]).to eq(new_community_topic_path(community))
      expect(row).to have_css(".dt-detail-row--text", text: I18n.t("custom.community.card.first_topic"))
      expect(row).to have_no_css(".dt-detail-row--count")
    end

    it "shows no card to a visitor while the group has no topic" do
      logout

      expect(proposal_page).to have_no_css(".dt-detail-community")
    end

    it "shows no card where the phase has no working group" do
      projekt_phase.settings.find_by(key: "feature.resource.show_community_button_in_proposal_sidebar").destroy!
      topic

      expect(proposal_page).to have_no_css(".dt-detail-community")
    end
  end

  describe "the page of the group" do
    it "sets the head above both columns, the row of the entry opens the main column" do
      page = main(community_path(community))

      expect(page).to have_css("> .dt-dashboard-head.-plain + .flex-layout")
      expect(page).to have_css("h1", text: I18n.t("custom.community.show.title"), exact_text: true, count: 1)
      expect(page).to have_css(".dt-dashboard-head a.back[href='#{proposal_path(proposal)}']",
                               text: I18n.t("custom.community.back_to_entry"))
      expect(page).to have_css(".dt-dashboard-head--intro", text: I18n.t("custom.community.show.intro"))
      entry = page.find(".flex-layout > .main-column > a.dt-dashboard-entry:first-child")
      expect(entry[:href]).to eq(proposal_path(proposal))
      expect(entry).to have_content("Shade at the playground")
      expect(page).to have_no_css(".resource-page--banner, .proposal-banner")
    end

    it "lists the topics as rows of one card: title, who and when, the number of comments" do
      first = topic(created_at: Time.zone.local(2026, 12, 6, 10))
      comment_on(first)

      page = main(community_path(community))

      expect(page).to have_css("h2.dt-dashboard-listhead--title",
                               text: I18n.t("custom.community.show.topics_title", count: 1))
      row = page.find("ul.dt-topic-rows > li.dt-topic-row > a[href='#{community_topic_path(community, first)}']")
      expect(row).to have_css(".dt-topic-row--title", text: "Which trees fit?")
      expect(row).to have_css(".dt-topic-row--meta", text: "Anna Example · 06.12.2026")
      expect(row).to have_css(".dt-topic-row--count .dt-sr",
                              text: I18n.t("custom.topics.row.comments", count: 1), visible: :all)
      expect(page).to have_no_css(".resource-item, .resources-list--switch-view-button")
    end

    it "offers the sorting from the second topic on and follows it" do
      topic(title: "Older topic", created_at: 3.days.ago)

      expect(main(community_path(community))).to have_no_css(".list-toolbar")

      topic(title: "Newer topic", created_at: 1.day.ago)

      page = main(community_path(community))
      expect(page).to have_css(".list-toolbar .resources-list--filter")
      expect(page.all(".dt-topic-row--title").map(&:text)).to eq(["Newer topic", "Older topic"])

      page = main(community_path(community, order: "oldest"))
      expect(page.all(".dt-topic-row--title").map(&:text)).to eq(["Older topic", "Newer topic"])
    end

    it "sets the button that adds a topic beside the heading of the list for who may take part" do
      topic

      page = main(community_path(community))
      expect(page).to have_css(".dt-dashboard-listhead a.button[href='#{new_community_topic_path(community)}']",
                               text: I18n.t("custom.community.show.new_topic"))

      logout

      expect(main(community_path(community))).to have_no_css(".dt-dashboard-listhead a.button")
    end

    it "says so in one card while there is no topic" do
      page = main(community_path(community))

      expect(page).to have_content(I18n.t("custom.community.show.empty_title"))
      expect(page).to have_content(I18n.t("custom.community.show.empty_text"))
      expect(page).to have_no_css(".dt-topic-rows, .list-toolbar")
    end

    it "names who takes part in a card of the side column" do
      comment_on(topic)

      card = main(community_path(community)).find("aside section.dt-community-people")

      expect(card).to have_css("h2", text: I18n.t("custom.community.show.participants"))
      expect(card).to have_css(".sidebar-users-list--image", count: 2)
      expect(card).to have_content(I18n.t("custom.community.show.participants_count", count: 2))
    end

    it "leads to a poll the author runs for the entry" do
      poll = Poll.new(name: "Which trees?", starts_at: 1.day.ago, ends_at: 9.days.from_now, related: proposal,
                      author: author, projekt_phase: projekt_phase).tap { |record| record.save!(validate: false) }

      page = main(community_path(community))

      expect(page).to have_css("aside a.dt-detail-row[href='#{proposal_poll_path(proposal, poll)}']",
                               text: "Which trees?")
    end

    it "marks a hidden topic for the administration and keeps it from everybody else" do
      hidden = topic(title: "Hidden topic")
      topic(title: "Open topic")
      hidden.hide

      expect(main(community_path(community))).to have_no_content("Hidden topic")

      login_as(create(:administrator).user)

      page = main(community_path(community))
      expect(page).to have_css("li.dt-topic-row.-hidden .dt-topic-row--meta",
                               text: I18n.t("custom.topics.row.hidden"))
    end
  end

  describe "the page of a group without a topic" do
    it "leads a visitor to the login and from there back to the group" do
      logout
      member.update!(password: "a-Long-Passw0rd!", password_confirmation: "a-Long-Passw0rd!")

      get community_path(community)

      expect(response).to redirect_to(new_user_session_path)

      post user_session_path, params: { user: { login: member.email, password: "a-Long-Passw0rd!" }}

      expect(response).to redirect_to(community_path(community))
    end

    it "leads somebody who is logged in but may not take part to the homepage with the reason" do
      login_as(create(:user))
      projekt_phase.update!(start_date: 3.days.ago, end_date: 1.day.ago)

      get community_path(community)

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to be_present
    end

    it "is open to a visitor once it has a topic" do
      topic
      logout

      get community_path(community)

      expect(response).to have_http_status(:ok)
    end
  end

  describe "the page of the group while the feature is switched off" do
    before { Setting["feature.community"] = nil }

    it "leads a visitor to the homepage without a message" do
      logout

      get community_path(community)

      expect(response).to redirect_to(root_path)
      expect(flash).to be_empty
    end

    it "leads the administration to the homepage" do
      login_as(create(:administrator).user)

      get community_path(community)

      expect(response).to redirect_to(root_path)
    end
  end

  describe "the page of a topic" do
    it "carries the title as the heading, then who brought it in, the text and the comments" do
      shown = topic(description: "First line\nSecond <b>line</b>", created_at: Time.zone.local(2026, 12, 6, 10))

      page = main(community_topic_path(community, shown))

      expect(page).to have_css("a.back[href='#{community_path(community)}']",
                               text: I18n.t("custom.community.back_to_community"))
      expect(page).to have_css(".flex-layout > .main-column > a.dt-dashboard-entry:first-child")
      expect(page).to have_css("h1", count: 1)
      card = page.find("article.dt-topic")
      expect(card).to have_css("h1", text: "Which trees fit?")
      expect(card).to have_css(".dt-topic--by", text: "Anna Example")
      expect(card).to have_css(".dt-topic--by time[datetime='2026-12-06']")
      expect(card).to have_css(".dt-topic--text p", text: "Second <b>line</b>")
      expect(card).to have_no_css(".dt-topic--text b")
      expect(card).to have_css(".dt-topic--text br")
      expect(page).to have_css(".main-column > article.dt-topic ~ * h2", count: 1)
      expect(page).to have_no_css(".resource-page--banner, .sidebar-card")
    end

    it "shows no card of the author to somebody else" do
      page = main(community_topic_path(community, topic))

      expect(page).to have_no_css("aside .dt-detail-card")
    end

    it "offers the author to change the topic and to delete it after asking" do
      own = topic(by: member)

      card = main(community_topic_path(community, own)).find("aside section.dt-detail-card")

      expect(card).to have_css("h2", text: I18n.t("custom.topics.show.own"))
      expect(card).to have_css("a.dt-detail-row[href='#{edit_community_topic_path(community, own)}']",
                               text: I18n.t("custom.shared.detail.edit"))
      delete_row = card.find("a.dt-detail-row.-danger[href='#{community_topic_path(community, own)}']")
      expect(delete_row).to have_content(I18n.t("custom.shared.detail.delete"))
      expect(delete_row["data-method"]).to eq("delete")
      expect(delete_row["data-confirm"]).to eq(I18n.t("custom.topics.show.delete_confirm"))
    end

    it "offers the administration to hide a topic after asking and to restore a hidden one" do
      shown = topic
      login_as(create(:administrator).user)

      row = main(community_topic_path(community, shown))
            .find("aside a.dt-detail-row[href='#{hide_community_topic_path(community, shown)}']")
      expect(row).to have_content(I18n.t("custom.community.sidebar.topic.hide"))
      expect(row["data-method"]).to eq("post")
      expect(row["data-confirm"]).to eq(I18n.t("custom.topics.show.hide_confirm"))

      post hide_community_topic_path(community, shown)

      expect(response).to redirect_to(community_path(community))
      expect(shown.reload).to be_hidden

      row = main(community_topic_path(community, shown))
            .find("aside a.dt-detail-row[href='#{restore_community_topic_path(community, shown)}']")
      expect(row).to have_content(I18n.t("custom.community.sidebar.topic.restore"))
      expect(row["data-method"]).to eq("post")

      post restore_community_topic_path(community, shown)

      expect(response).to redirect_to(community_topic_path(community, shown))
      expect(Topic.find(shown.id)).not_to be_hidden
    end
  end

  describe "the form of a topic" do
    it "stands in the form card below the head, every field with its name" do
      page = main(new_community_topic_path(community))

      expect(page).to have_css("h1", text: I18n.t("custom.topics.new.title"), count: 1)
      expect(page).to have_css(".dt-dashboard-head a.back[href='#{community_path(community)}']",
                               text: I18n.t("custom.community.back_to_community"))
      expect(page).to have_css(".dt-dashboard-head a.dt-dashboard-entry[href='#{proposal_path(proposal)}']")
      form = page.find(".main-content-card form")
      expect(form).to have_css("label[for='topic_title']", text: Topic.human_attribute_name(:title))
      expect(form).to have_css("label[for='topic_description']", text: Topic.human_attribute_name(:description))
      expect(form).to have_css("input[type='submit'][value='#{I18n.t("community.topic.form.new.submit_button")}']")
    end

    it "lists what to check above the fields and keeps what was typed" do
      post community_topics_path(community), params: { topic: { title: "Only a title", description: "" } }

      expect(response).to have_http_status(:ok)
      page = Capybara.string(response.body).find("main.dt-community")
      expect(page).to have_css(".main-content-card #error_explanation li", count: 1)
      expect(page).to have_field("topic_title", with: "Only a title")
      expect(page).to have_css("input[type='submit'][value='#{I18n.t("community.topic.form.create.submit_button")}']")
      expect(Topic.count).to eq(0)
    end

    it "creates the topic and leads back to the group" do
      post community_topics_path(community), params: { topic: { title: "Sun sails", description: "As a start." } }

      expect(response).to redirect_to(community_path(community))
      expect(community.topics.pluck(:title, :author_id)).to eq([["Sun sails", member.id]])
    end

    it "changes a topic of the author with the way back to the topic" do
      own = topic(by: member)

      page = main(edit_community_topic_path(community, own))

      expect(page).to have_css("h1", text: I18n.t("custom.topics.edit.title"), count: 1)
      expect(page).to have_css(".dt-dashboard-head a.back[href='#{community_topic_path(community, own)}']",
                               text: I18n.t("custom.community.back_to_topic"))
      expect(page).to have_field("topic_title", with: "Which trees fit?")

      patch community_topic_path(community, own), params: { topic: { title: "Which trees?" } }

      expect(response).to redirect_to(community_path(community))
      expect(own.reload.title).to eq("Which trees?")
    end

    it "deletes a topic of the author and keeps the topics of others" do
      own = topic(by: member)
      other = topic(title: "Of somebody else")

      delete community_topic_path(community, own)

      expect(response).to redirect_to(community_path(community))
      expect(Topic.where(id: own.id)).to be_empty

      delete community_topic_path(community, other)

      expect(Topic.where(id: other.id)).to exist
    end
  end

  describe "the old look" do
    before { allow(Setting).to receive(:new_design_enabled?).and_return(false) }

    it "still renders the group, a topic and the forms" do
      own = topic(by: member)

      [community_path(community), community_topic_path(community, own),
       new_community_topic_path(community), edit_community_topic_path(community, own)].each do |path|
        get path

        expect(response).to have_http_status(:ok)
        expect(response.body).not_to include("dt-community")
      end
    end
  end
end

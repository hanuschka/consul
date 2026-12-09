require "rails_helper"

# A notification as a row on "Mein Konto": what it is about, when, the way to it, and the
# button that marks it.
describe Users::Account::NotificationComponent, type: :component do
  let(:user) { create(:user) }
  let(:now) { Time.zone.local(2026, 12, 4, 15, 0) }

  around { |example| travel_to(now) { example.run } }

  def notify(notifiable, **attributes)
    Notification.create!(user: user, notifiable: notifiable, **attributes)
  end

  def row(notification)
    render_inline(described_class.new(notification: notification))
    page
  end

  def time_of(created_at)
    row(notify(create(:proposal, created_at: created_at))).find("time").text
  end

  it "names the kind, leads to the thing and offers to mark it as read" do
    notification = notify(create(:proposal, title: "A bench at the pond", created_at: now - 2.hours))

    row(notification)

    expect(page).to have_css "li#notification_#{notification.id}.account-notification.-unread"
    expect(page.find(".account-notification--meta").text.squish)
      .to eq("#{Proposal.model_name.human} · #{I18n.t("custom.account.notifications.time.hours", count: 2)}")
    expect(page).to have_link "A bench at the pond", href: "/notifications/#{notification.id}"
    expect(page.find("form")["action"]).to eq("/notifications/#{notification.id}/mark_as_read")
    expect(page).to have_button I18n.t("custom.account.notifications.mark_read_label", title: "A bench at the pond")
    expect(page.find("button")["title"]).to eq(I18n.t("custom.account.notifications.mark_read"))
    expect(page.find("button").text.strip).to be_empty
    expect(page.all(".account-notification--text > *").map { |part| part[:class] })
      .to eq(%w[account-notification--title account-notification--meta])
    expect(page).to have_css ".account-notification--meta i.fa-lightbulb[aria-hidden='true']"
  end

  it "says when: today as a distance, yesterday with the time, before that the day" do
    expect(time_of(now - 20.seconds)).to eq(I18n.t("custom.account.notifications.time.now"))
    expect(time_of(now - 1.minute)).to eq(I18n.t("custom.account.notifications.time.minutes", count: 1))
    expect(time_of(now - 59.minutes)).to eq(I18n.t("custom.account.notifications.time.minutes", count: 59))
    expect(time_of(now - 3.hours)).to eq(I18n.t("custom.account.notifications.time.hours", count: 3))
    expect(time_of(Time.zone.local(2026, 12, 3, 12, 16))).to eq(I18n.t("custom.account.notifications.time.yesterday", time: "12:16"))
    expect(time_of(Time.zone.local(2026, 11, 2, 9, 0))).to eq("2 November")
    expect(time_of(Time.zone.local(2025, 12, 24, 9, 0))).to eq("24 December 2025")
  end

  it "shows the text of a comment as plain text and names a reply" do
    proposal = create(:proposal)
    comment = create(:comment, commentable: proposal, body: "We will look at it")
    reply = create(:comment, commentable: proposal, parent: comment, body: "Thank you")

    row(notify(comment))
    expect(page.find(".account-notification--meta").text.squish).to start_with(Comment.model_name.human)
    expect(page.find(".account-notification--body").text).to eq("We will look at it")

    row(notify(reply))
    expect(page.find(".account-notification--meta").text.squish).to start_with(I18n.t("custom.account.notifications.kind.comment_reply"))
  end

  it "offers to mark a read one as unread" do
    notification = notify(create(:proposal, title: "A bench at the pond"), read_at: now)

    row(notification)

    expect(page).to have_css "li.account-notification"
    expect(page).not_to have_css "li.-unread"
    expect(page.find("form")["action"]).to eq("/notifications/#{notification.id}/mark_as_unread")
    expect(page).to have_button I18n.t("custom.account.notifications.mark_unread_label", title: "A bench at the pond")
    expect(page.find("button")["title"]).to eq(I18n.t("custom.account.notifications.mark_unread"))
  end

  it "only says that the thing is gone once it is hidden, and can still be marked" do
    proposal = create(:proposal)
    notification = notify(proposal)
    proposal.hide

    row(Notification.find(notification.id))

    expect(page.find(".account-notification--title").text.strip).to eq(I18n.t("notifications.notification.notifiable_hidden"))
    expect(page).not_to have_css "time"
    expect(page).not_to have_link
    expect(page).to have_css "form.js-account-notification-mark"
  end
end

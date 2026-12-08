require "rails_helper"

describe Newsletter, "recipients of the newsletter email" do
  def group_with(*filters)
    create(:recipient_group).tap do |group|
      filters.each { |attributes| create(:recipient_group_filter, recipient_group: group, **attributes) }
    end
  end

  def sent_to
    ActionMailer::Base.deliveries.flat_map(&:to)
  end

  let(:agreed) do
    create(:user, email: "agreed@example.org").tap { |user| user.update_column(:newsletter, true) }
  end
  let(:silent) { create(:user, email: "silent@example.org", newsletter: false) }

  it "sends the newsletter to the confirmed accounts that switched the newsletter on" do
    agreed
    silent
    newsletter = create(:newsletter, body: "<p>Hallo</p>", recipient_group: group_with({}))

    newsletter.deliver

    expect(sent_to).to eq ["agreed@example.org"]
  end

  it "does not send the newsletter to an account that is not confirmed, even with the switch on" do
    create(:user, :unconfirmed, email: "pending@example.org").update_column(:newsletter, true)
    newsletter = create(:newsletter, body: "<p>Hallo</p>", recipient_group: group_with({}),
                                     respect_newsletter_optout: false)

    expect { newsletter.deliver }.not_to change { ActionMailer::Base.deliveries.count }
    expect(newsletter.list_of_recipient_emails).to eq []
  end

  it "does not send the newsletter to the members taken out by an exclude filter" do
    group = group_with({ kind: "manual_users", params: { "user_ids" => [agreed.id, silent.id] }},
                       { kind: "manual_users", operator: "exclude", params: { "user_ids" => [silent.id] }})
    newsletter = create(:newsletter, body: "<p>Hallo</p>", respect_newsletter_optout: false,
                                     recipient_group: group)

    newsletter.deliver

    expect(sent_to).to eq ["agreed@example.org"]
  end

  # pins today's behaviour: an older group without filters takes its user list as it is
  it "sends the newsletter to an unconfirmed administrator of an older group while opt-out is off" do
    admin = create(:administrator, user: create(:user, :unconfirmed, email: "admin@example.org")).user
    group = create(:recipient_group, origin_class_name: "User", access_method: "administrators_ids")
    newsletter = create(:newsletter, body: "<p>Hallo</p>", recipient_group: group,
                                     respect_newsletter_optout: false)

    newsletter.deliver

    expect(sent_to).to eq [admin.email]
  end

  it "does not send the newsletter to that administrator while the opt-out switch is on" do
    create(:administrator, user: create(:user, :unconfirmed, email: "admin@example.org"))
      .user.update_column(:newsletter, true)
    group = create(:recipient_group, origin_class_name: "User", access_method: "administrators_ids")
    newsletter = create(:newsletter, body: "<p>Hallo</p>", recipient_group: group)

    expect { newsletter.deliver }.not_to change { ActionMailer::Base.deliveries.count }
    expect(newsletter.list_of_recipient_emails).to eq []
  end
end

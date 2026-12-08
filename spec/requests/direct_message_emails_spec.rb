require "rails_helper"

describe "Emails about a private message sent from a profile page", type: :request do
  include ActiveJob::TestHelper

  # new accounts start with the switch off (see the last group), so it is switched on after creation
  let(:sender) { accepting_user }
  let(:receiver) { accepting_user }

  def accepting_user(user = create(:user))
    user.tap { |record| record.update!(email_on_direct_message: true) }
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    ActionMailer::Base.deliveries.clear
  end

  def send_message(to: receiver, title: "Hello", body: "Shall we meet at the market?")
    post user_direct_messages_path(to), params: { direct_message: { title: title, body: body }}
  end

  def mail_to_receiver
    have_enqueued_mail(Mailer, :direct_message_for_receiver)
  end

  def copy_to_sender
    have_enqueued_mail(Mailer, :direct_message_for_sender)
  end

  def staff_user(role)
    case role
    when :administrator then create(:administrator).user
    when :deficiency_report_officer then create(:deficiency_report_officer).user
    when :deficiency_report_manager then create(:deficiency_report_manager).user
    end
  end

  describe "both people keep private messages switched on" do
    before { login_as(sender) }

    it "mails the receiver and sends the sender a copy" do
      expect { send_message }.to mail_to_receiver.and copy_to_sender

      message = DirectMessage.last
      expect(message).to have_attributes(sender: sender, receiver: receiver, title: "Hello")
      expect(response).to redirect_to(user_direct_message_path(receiver, message))
    end

    it "delivers the message to the receiver's address and the copy to the sender's address" do
      perform_enqueued_jobs { send_message }

      expect(ActionMailer::Base.deliveries.map(&:to)).to contain_exactly([receiver.email], [sender.email])
    end

    it "sends again for every message" do
      expect { 2.times { send_message } }
        .to mail_to_receiver.exactly(2).times.and copy_to_sender.exactly(2).times
    end
  end

  describe "the receiver switched private messages off" do
    before { receiver.update!(email_on_direct_message: false) }

    it "refuses the message from a citizen and mails nobody" do
      login_as(sender)

      expect { send_message }.not_to mail_to_receiver
      expect(response).to have_http_status(:forbidden)
      expect(DirectMessage.count).to eq 0
    end

    it "does not send the sender a copy either" do
      login_as(sender)

      expect { send_message }.not_to copy_to_sender
    end

    %i[administrator deficiency_report_officer deficiency_report_manager].each do |role|
      it "still mails the receiver when the sender has the role #{role.to_s.humanize(capitalize: false)}" do
        staff = staff_user(role)
        login_as(staff)

        expect { send_message }.to mail_to_receiver.and copy_to_sender
        expect(DirectMessage.last).to have_attributes(sender: staff, receiver: receiver)
      end
    end

    # pins today's behaviour: moderators are not among the staff who may reach users who switched it off
    it "refuses the message from a moderator who accepts private messages himself" do
      login_as(accepting_user(create(:moderator).user))

      expect { send_message }.not_to mail_to_receiver
      expect(response).to have_http_status(:forbidden)
      expect(DirectMessage.count).to eq 0
    end
  end

  describe "the sender switched private messages off" do
    before { sender.update!(email_on_direct_message: false) }

    it "does not let a citizen send a message at all" do
      login_as(sender)

      expect { send_message }.not_to mail_to_receiver
      expect(response).to redirect_to(root_path)
      expect(DirectMessage.count).to eq 0
    end

    it "lets an administrator send it anyway" do
      admin = create(:administrator).user
      admin.update!(email_on_direct_message: false)
      login_as(admin)

      expect { send_message }.to mail_to_receiver.and copy_to_sender
      expect(DirectMessage.last.sender).to eq admin
    end
  end

  describe "the daily limit of messages per sender" do
    before { login_as(sender) }

    it "allows three messages a day by default" do
      expect(Setting["direct_message_max_per_day"].to_i).to eq 3

      expect { 3.times { send_message(to: accepting_user) } }
        .to mail_to_receiver.exactly(3).times
    end

    it "mails nobody about the fourth message of the day" do
      3.times { create_message_today(to: create(:user)) }

      expect { send_message }.not_to mail_to_receiver
      expect(response).to have_http_status(:ok)
      expect(DirectMessage.where(receiver: receiver)).not_to exist
    end

    it "does not send the copy for the fourth message either" do
      3.times { create_message_today(to: create(:user)) }

      expect { send_message }.not_to copy_to_sender
    end

    it "counts again from the next day" do
      3.times { create_message_today(to: create(:user)) }
      DirectMessage.update_all(created_at: 1.day.ago)

      expect { send_message }.to mail_to_receiver.and copy_to_sender
    end

    it "applies to administrators too" do
      admin = create(:administrator).user
      login_as(admin)
      3.times { create_message_today(from: admin, to: create(:user)) }

      expect { send_message }.not_to mail_to_receiver
      expect(DirectMessage.where(sender: admin, receiver: receiver)).not_to exist
    end

    it "has no limit when the setting is 0" do
      set_setting("direct_message_max_per_day", 0)
      3.times { create_message_today(to: create(:user)) }

      expect { send_message }.to mail_to_receiver.and copy_to_sender
    end

    def create_message_today(to:, from: sender)
      DirectMessage.create!(sender: from, receiver: to, title: "Earlier", body: "Earlier message")
    end
  end

  it "mails nobody when the message has no text" do
    login_as(sender)

    expect { send_message(body: "") }.not_to mail_to_receiver
    expect(response).to have_http_status(:ok)
    expect(DirectMessage.count).to eq 0
  end

  it "mails nobody when nobody is logged in" do
    expect { send_message }.not_to mail_to_receiver
    expect(response).to redirect_to(root_path)
    expect(DirectMessage.count).to eq 0
  end

  it "queues the receiver's mail but does not deliver it to a placeholder address" do
    receiver.update_column(:email, "placeholder@example.com")
    login_as(sender)

    perform_enqueued_jobs { send_message }

    expect(DirectMessage.last.receiver).to eq receiver
    expect(ActionMailer::Base.deliveries.map(&:to)).to eq [[sender.email]]
  end

  describe "the switch for new accounts" do
    it "is off for new accounts while GDPR conformity is switched on, as it is by default" do
      expect(Setting["extended_feature.gdpr.gdpr_conformity"]).to be_present

      expect(create(:user).email_on_direct_message).to be false
    end

    it "is on for new accounts when GDPR conformity is switched off" do
      set_setting("extended_feature.gdpr.gdpr_conformity", nil)

      expect(create(:user).email_on_direct_message).to be true
    end
  end
end

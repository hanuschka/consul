require "rails_helper"

describe "Email the author sends to himself from the proposal dashboard", type: :request do
  include ActiveJob::TestHelper

  let(:author) { create(:user, last_sign_in_at: 1.day.ago) }
  let(:proposal) { create(:proposal, author: author) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    ActionMailer::Base.deliveries.clear
  end

  def press_send
    post proposal_dashboard_mailing_index_path(proposal)
  end

  def forward_mail
    have_enqueued_mail(Dashboard::Mailer, :forward).with(proposal)
  end

  describe "the author presses the button" do
    before { login_as(author) }

    it "mails the proposal" do
      expect { press_send }.to forward_mail

      expect(response).to redirect_to(new_proposal_dashboard_mailing_path(proposal))
    end

    it "delivers it to the author's own address only" do
      perform_enqueued_jobs { press_send }

      expect(ActionMailer::Base.deliveries.map(&:to)).to eq [[author.email]]
      expect(ActionMailer::Base.deliveries.last.subject).to eq proposal.title
    end

    # pins today's behaviour: there is no limit, every press sends the mail again
    it "sends again on every press" do
      expect { 3.times { press_send } }.to forward_mail.exactly(3).times
    end

    # pins today's behaviour: the setting that silences the other dashboard emails does not apply here
    it "delivers it although dashboard notification emails are switched off" do
      set_setting("feature.dashboard.notification_emails", nil)

      perform_enqueued_jobs { press_send }

      expect(ActionMailer::Base.deliveries.map(&:to)).to eq [[author.email]]
    end
  end

  describe "somebody else presses the button" do
    it "mails nothing when another citizen tries it" do
      login_as(create(:user))

      expect { press_send }.not_to have_enqueued_mail(Dashboard::Mailer, :forward)
      expect(response).to redirect_to(root_path)
    end

    it "mails nothing when an administrator who is not the author tries it" do
      login_as(create(:administrator).user)

      expect { press_send }.not_to have_enqueued_mail(Dashboard::Mailer, :forward)
      expect(response).to redirect_to(root_path)
    end

    it "mails nothing when nobody is logged in" do
      expect { press_send }.not_to have_enqueued_mail(Dashboard::Mailer, :forward)
      expect(response).to redirect_to(new_user_session_path)
    end
  end
end

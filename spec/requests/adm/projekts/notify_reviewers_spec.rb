require "rails_helper"

describe "Adm projekt: notify reviewers", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def projekt_manager_of(projekt, *permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  def notify_reviewers
    post notify_reviewers_adm_projekts_projekt_path(projekt)
  end

  context "as an administrator" do
    before { login_as(admin) }

    it "mails the projekt managers who may review the projekt and returns to the projekt page" do
      reviewer = projekt_manager_of(projekt, :review)

      expect { notify_reviewers }
        .to have_enqueued_mail(NotificationServiceMailer, :new_projekt).with(reviewer.id, projekt.id)

      expect(response).to redirect_to(page_path(projekt.page.slug))
      expect(flash[:notice]).to eq I18n.t("adm.projekts.projekts.notify_reviewers.success")
    end

    it "mails the reviewers again when it is triggered a second time" do
      # pins today's behaviour: there is no guard against asking for the same review twice
      reviewer = projekt_manager_of(projekt, :review)

      expect { 2.times { notify_reviewers } }
        .to have_enqueued_mail(NotificationServiceMailer, :new_projekt).with(reviewer.id, projekt.id).twice
    end

    it "sends nothing when no projekt manager may review the projekt" do
      projekt_manager_of(projekt, :manage)

      expect { notify_reviewers }.not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt)
    end
  end

  context "as a plain user" do
    before { login_as(create(:user)) }

    it "sends nothing" do
      projekt_manager_of(projekt, :review)

      expect { notify_reviewers }.not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt)
    end
  end
end

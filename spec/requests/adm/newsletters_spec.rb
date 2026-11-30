require "rails_helper"

describe "Newsletters in /adm", type: :request do
  let(:admin) { create(:administrator).user }
  let(:reader) { create(:user, email: "reader@example.org") }
  let(:group) do
    create(:recipient_group).tap do |group|
      create(:recipient_group_filter, recipient_group: group, kind: "manual_users",
                                      params: { "user_ids" => [reader.id] })
    end
  end
  let(:newsletter) do
    create(:newsletter, body: "<p>Hallo</p>", recipient_group: group, respect_newsletter_optout: false)
  end

  def html_of(email)
    email.html_part&.decoded || email.body.decoded
  end

  describe "sending" do
    def deliver
      post deliver_adm_newsletter_path(newsletter)
    end

    it "sends the newsletter to its recipients and marks it as sent" do
      login_as(admin)

      expect { deliver }.to change { ActionMailer::Base.deliveries.count }.by(1)

      expect(ActionMailer::Base.deliveries.last.to).to eq ["reader@example.org"]
      expect(newsletter.reload).not_to be_draft
      expect(response).to redirect_to(adm_newsletter_path(newsletter))
      expect(flash[:notice]).to eq I18n.t("adm.newsletters.show.deliver_success")
    end

    it "freezes the content blocks into the body when sending" do
      newsletter = create(:newsletter, recipient_group: group, respect_newsletter_optout: false)
      create(:site_customization_content_block, newsletter: newsletter, body: "<p>Aus dem Block</p>")
      login_as(admin)

      post deliver_adm_newsletter_path(newsletter)

      expect(newsletter.reload.body).to include "<p>Aus dem Block</p>"
      expect(html_of(ActionMailer::Base.deliveries.last)).to include "Aus dem Block"
    end

    it "does not send a newsletter without content" do
      newsletter = create(:newsletter, recipient_group: group, respect_newsletter_optout: false)
      login_as(admin)

      expect { post deliver_adm_newsletter_path(newsletter) }
        .not_to change { ActionMailer::Base.deliveries.count }

      expect(newsletter.reload).to be_draft
      expect(response).to redirect_to(adm_newsletter_path(newsletter))
      expect(flash[:alert]).to eq I18n.t("adm.newsletters.show.deliver_no_content")
    end

    it "sends a newsletter that was already sent once more to everyone" do
      login_as(admin)
      deliver

      expect { deliver }.to change { ActionMailer::Base.deliveries.count }.by(1)
    end

    it "is refused to a projekt manager who manages all projekts" do
      login_as(create(:projekt_manager, :manage_all).user)

      expect { deliver }.not_to change { ActionMailer::Base.deliveries.count }

      expect(newsletter.reload).to be_draft
      expect(response).to redirect_to(root_path)
    end

    it "is refused to a citizen" do
      login_as(create(:user))

      expect { deliver }.not_to change { ActionMailer::Base.deliveries.count }

      expect(newsletter.reload).to be_draft
      expect(response).to redirect_to(root_path)
    end
  end

  describe "test email" do
    def send_test
      post send_test_adm_newsletter_path(newsletter)
    end

    it "goes only to the administrator who asked for it and leaves the newsletter a draft" do
      login_as(admin)

      expect { send_test }.to change { ActionMailer::Base.deliveries.count }.by(1)

      expect(ActionMailer::Base.deliveries.last.to).to eq [admin.email]
      expect(newsletter.reload).to be_draft
      expect(response).to redirect_to(adm_newsletter_path(newsletter))
      expect(flash[:notice]).to eq I18n.t("adm.newsletters.show.send_test_success")
    end

    it "is refused to a projekt manager who manages all projekts" do
      login_as(create(:projekt_manager, :manage_all).user)

      expect { send_test }.not_to change { ActionMailer::Base.deliveries.count }

      expect(response).to redirect_to(root_path)
    end
  end

  describe "managing" do
    it "creates a draft and opens it for editing" do
      login_as(admin)

      post adm_newsletters_path, params: {
        newsletter: { subject: "Neues aus dem Rathaus", from: "rathaus@example.org", recipient_group_id: group.id }
      }

      created = Newsletter.find_by!(subject: "Neues aus dem Rathaus")
      expect(created).to be_draft
      expect(response).to redirect_to(edit_adm_newsletter_path(created))
    end

    it "is not created by a projekt manager who manages all projekts" do
      login_as(create(:projekt_manager, :manage_all).user)

      post adm_newsletters_path, params: {
        newsletter: { subject: "Neues aus dem Rathaus", from: "rathaus@example.org", recipient_group_id: group.id }
      }

      expect(Newsletter.count).to eq 0
      expect(response).to redirect_to(root_path)
    end

    it "lets the subject of a sent newsletter still be changed" do
      newsletter.update!(sent_at: Time.current)
      login_as(admin)

      patch adm_newsletter_path(newsletter), params: { newsletter: { subject: "Korrigierter Betreff" } }

      expect(newsletter.reload.subject).to eq "Korrigierter Betreff"
      expect(response).to redirect_to(adm_newsletter_path(newsletter))
    end

    it "takes a deleted newsletter out of the list without erasing it" do
      login_as(admin)

      delete adm_newsletter_path(newsletter)

      expect(Newsletter.count).to eq 0
      expect(Newsletter.with_hidden.count).to eq 1
      expect(response).to redirect_to(adm_newsletters_path)
    end
  end
end

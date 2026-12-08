require "rails_helper"

describe OnBehalfOfAccountMailer do
  let(:helpers) { Rails.application.routes.url_helpers }
  let(:user) { create(:user, email: "erika@example.org") }
  let(:token) { "reset-token-123" }

  describe "#account_created" do
    let(:mail) { described_class.account_created(user, token) }

    def preview_token_from(mail)
      CGI.unescape(mail.body.decoded[/preview_token=([^"&\s]+)/, 1].to_s)
    end

    it "goes to the person the account was created for" do
      expect(mail.to).to eq ["erika@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject)
        .to eq I18n.t("custom.on_behalf_of_account.mailers.account_created.subject", locale: user.locale)
    end

    it "greets the user and names the account email" do
      body = mail.body.decoded

      expect(body).to include "#{user.recipient_greeting},"
      expect(body).to include "erika@example.org"
    end

    it "links to the password form with the reset token and to the password reset page" do
      body = mail.body.decoded

      expect(body).to include helpers.edit_user_password_path(reset_password_token: token)
      expect(body).to include helpers.new_user_password_path
    end

    it "has no link to a contribution when none is given" do
      expect(mail.body.decoded).not_to include "preview_token"
    end

    it "still works with the two arguments of an older revision" do
      expect { described_class.account_created(user, token).deliver_now }
        .to change { ActionMailer::Base.deliveries.count }.by(1)
    end

    it "sends nothing when the user has no email address" do
      user.update_column(:email, nil)

      expect(described_class.account_created(user.reload, token).message).to be_a ActionMailer::Base::NullMail
    end

    it "sends nothing without a user" do
      expect(described_class.account_created(nil, token).message).to be_a ActionMailer::Base::NullMail
    end

    context "with the contribution submitted in the user's name" do
      let(:proposal) { create(:proposal, title: "Ein Spielplatz am Fluss") }
      let(:mail) { described_class.account_created(user, token, proposal) }

      it "links to the contribution by its title" do
        body = mail.body.decoded

        expect(body).to include "Ein Spielplatz am Fluss"
        expect(body).to include helpers.proposal_path(proposal)
      end

      it "signs the link with a preview token for exactly that contribution" do
        gid = ResourcePreviewToken.resource_gid(preview_token_from(mail),
                                                purpose: OnBehalfOfAccountMailer::PREVIEW_PURPOSE)

        expect(gid).to eq proposal.to_gid.to_s
      end

      it "lets the preview token expire after 30 days" do
        token_in_mail = preview_token_from(mail)

        travel_to(31.days.from_now) do
          expect(ResourcePreviewToken.resource_gid(token_in_mail,
                                                   purpose: OnBehalfOfAccountMailer::PREVIEW_PURPOSE)).to be_nil
        end
      end
    end

    context "when the contribution has no public route" do
      let(:proposal) { create(:proposal, title: "Ein Spielplatz am Fluss") }
      before { allow(Sentry).to receive(:capture_message) }

      it "still sends the mail without the contribution link when no route matches" do
        allow_any_instance_of(described_class).to receive(:polymorphic_url)
          .and_raise(ActionController::UrlGenerationError.new("no route"))

        body = described_class.account_created(user, token, proposal).body.decoded

        expect(body).not_to include "Ein Spielplatz am Fluss"
        expect(body).to include helpers.edit_user_password_path(reset_password_token: token)
      end

      it "reports the missing link to Sentry as a warning" do
        allow_any_instance_of(described_class).to receive(:polymorphic_url).and_raise(NoMethodError)

        described_class.account_created(user, token, proposal).message

        expect(Sentry).to have_received(:capture_message).with(
          "On behalf of account mail sent without a link to its resource",
          level: :warning,
          extra: hash_including(resource: "Proposal##{proposal.id}")
        )
      end
    end
  end
end

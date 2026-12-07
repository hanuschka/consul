require "rails_helper"

describe "Emails to the staff about a proposal", type: :request do
  include ActiveJob::TestHelper

  let(:author) { create(:user) }
  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
      phase.projekt.update!(activated: true)
    end
  end
  let!(:notified) { create(:administrator, user: create(:user, adm_email_on_new_proposal: true)).user }
  let!(:silent) { create(:administrator, user: create(:user, adm_email_on_new_proposal: false)).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    InvisibleCaptcha.timestamp_enabled = false
    login_as(author)
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  describe "the author publishes a proposal that was saved unpublished" do
    let!(:proposal) { create(:proposal, author: author, projekt_phase: projekt_phase, published_at: nil) }

    def publish
      patch publish_proposal_path(proposal)
    end

    it "mails the administrators who switched on emails for new proposals" do
      expect { publish }
        .to have_enqueued_mail(NotificationServiceMailer, :new_proposal).with(notified.id, proposal.id)

      expect(proposal.reload).to be_published
    end

    it "does not mail administrators who left the switch off" do
      expect { publish }
        .not_to have_enqueued_mail(NotificationServiceMailer, :new_proposal).with(silent.id, proposal.id)
    end

    it "does not mail the author" do
      create(:administrator, user: author)
      author.update!(adm_email_on_new_proposal: true)

      expect { publish }
        .not_to have_enqueued_mail(NotificationServiceMailer, :new_proposal).with(author.id, proposal.id)
    end
  end

  describe "the author edits a proposal" do
    def edit(proposal)
      translation = proposal.translations.first

      patch proposal_path(proposal), params: { proposal: { translations_attributes: { "0" => {
        id: translation.id, locale: translation.locale,
        title: "A better title", description: translation.description
      }}}}
    end

    # pins today's behaviour: every saved edit of a published proposal announces it as new again
    it "mails the staff again when the proposal is already published" do
      proposal = create(:proposal, author: author, projekt_phase: projekt_phase)

      expect { edit(proposal) }
        .to have_enqueued_mail(NotificationServiceMailer, :new_proposal).with(notified.id, proposal.id)

      expect(proposal.reload.title).to eq "A better title"
    end

    it "does not mail administrators who left the switch off" do
      proposal = create(:proposal, author: author, projekt_phase: projekt_phase)

      expect { edit(proposal) }
        .not_to have_enqueued_mail(NotificationServiceMailer, :new_proposal).with(silent.id, proposal.id)
    end

    it "sends nothing while the proposal is not published" do
      proposal = create(:proposal, author: author, projekt_phase: projekt_phase, published_at: nil)

      expect { edit(proposal) }.not_to have_enqueued_mail(NotificationServiceMailer, :new_proposal)

      expect(proposal.reload.title).to eq "A better title"
    end

    it "sends nothing when somebody else tries to edit the proposal" do
      proposal = create(:proposal, projekt_phase: projekt_phase)

      expect { edit(proposal) }.not_to have_enqueued_mail(NotificationServiceMailer, :new_proposal)

      expect(proposal.reload.title).not_to eq "A better title"
    end
  end
end

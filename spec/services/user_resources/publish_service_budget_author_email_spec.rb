require "rails_helper"

# Publishing a contribution confirms it to its author; budget proposals get their own email.
describe UserResources::PublishService do
  include ActiveJob::TestHelper

  let(:author) { create(:user) }

  before { ActionMailer::Base.deliveries.clear }

  describe "a budget proposal" do
    let(:investment) { create(:budget_investment, author: author, draft: true, published_at: nil) }

    it "mails the author the confirmation for budget proposals" do
      expect { described_class.call(investment) }
        .to have_enqueued_mail(Mailer, :budget_investment_created).with(investment)

      expect(investment.reload.published_at).to be_present
    end

    it "does not send the confirmation for proposals" do
      expect { described_class.call(investment) }.not_to have_enqueued_mail(Mailer, :proposal_created)
    end

    it "delivers the confirmation to the author's address" do
      perform_enqueued_jobs { described_class.call(investment) }

      expect(ActionMailer::Base.deliveries.map(&:to)).to include [author.email]
    end

    # pins today's behaviour: guests (web guests and unlinked WhatsApp numbers) carry a
    # placeholder address at example.com, and the mailer drops every mail to such an address
    it "delivers nothing to a guest author with a placeholder address" do
      author.update_columns(email: "guest-#{author.id}@example.com")

      perform_enqueued_jobs { described_class.call(investment) }

      expect(investment.reload).not_to be_draft
      expect(ActionMailer::Base.deliveries.flat_map(&:to)).not_to include author.email
    end
  end

  describe "a proposal" do
    let(:proposal) { create(:proposal, author: author, draft: true, published_at: nil) }

    it "does not send the budget proposal confirmation" do
      expect { described_class.call(proposal) }
        .not_to have_enqueued_mail(Mailer, :budget_investment_created)

      expect(proposal.reload).to be_published
    end

    it "sends the proposal confirmation instead" do
      expect { described_class.call(proposal) }
        .to have_enqueued_mail(Mailer, :proposal_created).with(proposal)
    end
  end
end

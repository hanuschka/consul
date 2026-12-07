require "rails_helper"

# Publishing a contribution is what tells the staff about it.
describe UserResources::PublishService do
  include ActiveJob::TestHelper

  let(:author) { create(:user) }

  def administrator(**switches)
    create(:administrator, user: create(:user, **switches)).user
  end

  describe "a budget proposal" do
    let(:investment) { create(:budget_investment, author: author, draft: true, published_at: nil) }

    it "mails the administrators who switched on emails for new budget proposals" do
      notified = administrator(adm_email_on_new_budget_investment: true)

      expect { described_class.call(investment) }
        .to have_enqueued_mail(NotificationServiceMailer, :new_budget_investment)
        .with(notified.id, investment.id)
    end

    it "mails nobody when no administrator switched on emails for new budget proposals" do
      administrator(adm_email_on_new_budget_investment: false)

      expect { described_class.call(investment) }
        .not_to have_enqueued_mail(NotificationServiceMailer, :new_budget_investment)
    end

    it "does not mail the author" do
      create(:administrator, user: author)
      author.update!(adm_email_on_new_budget_investment: true)

      expect { described_class.call(investment) }
        .not_to have_enqueued_mail(NotificationServiceMailer, :new_budget_investment)
    end
  end

  describe "a proposal" do
    let(:proposal) { create(:proposal, author: author, draft: true, published_at: nil) }

    it "mails the administrators who switched on emails for new proposals" do
      notified = administrator(adm_email_on_new_proposal: true)

      expect { described_class.call(proposal) }
        .to have_enqueued_mail(NotificationServiceMailer, :new_proposal).with(notified.id, proposal.id)
    end

    it "mails nobody when no administrator switched on emails for new proposals" do
      administrator(adm_email_on_new_proposal: false)

      expect { described_class.call(proposal) }
        .not_to have_enqueued_mail(NotificationServiceMailer, :new_proposal)
    end
  end
end

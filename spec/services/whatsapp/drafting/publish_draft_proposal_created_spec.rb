require "rails_helper"

# A citizen confirms a proposal drafted with the WhatsApp bot.
describe Whatsapp::Drafting::PublishDraftService do
  include ActiveJob::TestHelper

  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now)
  end
  let(:account) { create(:whatsapp_account) }
  let!(:proposal) do
    create(:proposal, author: account.user, projekt_phase: projekt_phase, draft: true, published_at: nil)
  end
  let(:conversation) do
    create(:whatsapp_conversation, whatsapp_account: account, projekt_phase: projekt_phase,
                                   draft_resource: proposal)
  end

  def publish
    described_class.call(conversation: conversation)
  end

  def unscoped_proposal
    Proposal.unscope(where: :draft).find(proposal.id)
  end

  it "mails the author proposal_created when the draft is published" do
    expect { expect(publish).to eq proposal }
      .to have_enqueued_mail(Mailer, :proposal_created).with(proposal)

    expect(unscoped_proposal).to be_published

    perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob)
    expect(ActionMailer::Base.deliveries.map(&:to)).to include [account.user.email]
  end

  it "sends nothing again for a draft that is already published" do
    proposal.update_columns(draft: false, published_at: 1.hour.ago)

    expect { expect(publish).to eq proposal }.not_to have_enqueued_mail(Mailer, :proposal_created)
  end

  it "sends nothing when the draft failed a hard criterion of the phase" do
    UserResourceCriteria.create!(projekt_phase: projekt_phase, kind: "hard",
                                 name: "Public ground", ai_instruction: "Is it on public ground?")
    proposal.update_columns(ai_evaluation_result: { "stage" => "hard_failed" })

    expect { expect(publish).to eq :criteria_failed }.not_to have_enqueued_mail(Mailer, :proposal_created)

    expect(unscoped_proposal).not_to be_published
  end

  # pins today's behaviour: a guest who writes via WhatsApp without a linked account has a
  # placeholder address, so the confirmation is queued but never delivered
  it "queues but does not deliver the email for an author with a placeholder address" do
    account.user.update_columns(email: "whatsapp-guest@example.com")

    expect { publish }.to have_enqueued_mail(Mailer, :proposal_created).with(proposal)
    perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob)

    expect(unscoped_proposal).to be_published
    expect(ActionMailer::Base.deliveries).to be_empty
  end
end

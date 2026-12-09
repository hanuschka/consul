require "rails_helper"

# A citizen confirms a budget proposal drafted with the WhatsApp bot.
describe Whatsapp::Drafting::PublishDraftService do
  include ActiveJob::TestHelper

  let(:budget) { create(:budget, :with_heading, :accepting_now) }
  let(:account) { create(:whatsapp_account) }
  let!(:investment) do
    create(:budget_investment, author: account.user, heading: budget.heading, draft: true, published_at: nil)
  end
  let(:conversation) do
    create(:whatsapp_conversation, whatsapp_account: account, projekt_phase: budget.projekt_phase,
                                   draft_resource: investment)
  end

  def publish
    described_class.call(conversation: conversation)
  end

  def unscoped_investment
    Budget::Investment.unscope(where: :draft).find(investment.id)
  end

  it "mails the author budget_investment_created when the draft is published" do
    expect { expect(publish).to eq investment }
      .to have_enqueued_mail(Mailer, :budget_investment_created).with(investment)

    expect(unscoped_investment).not_to be_draft
  end

  it "sends nothing when the draft failed a hard criterion of the phase" do
    UserResourceCriteria.create!(projekt_phase: budget.projekt_phase, kind: "hard",
                                 name: "Public ground", ai_instruction: "Is it on public ground?")
    investment.update_columns(ai_evaluation_result: { "stage" => "hard_failed" })

    expect { expect(publish).to eq :criteria_failed }
      .not_to have_enqueued_mail(Mailer, :budget_investment_created)

    expect(unscoped_investment).to be_draft
  end

  it "sends nothing again for a draft that is already published" do
    investment.update_columns(draft: false, published_at: 1.hour.ago)

    expect { expect(publish).to eq investment }
      .not_to have_enqueued_mail(Mailer, :budget_investment_created)
  end
end

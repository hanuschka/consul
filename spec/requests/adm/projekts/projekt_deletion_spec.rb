require "rails_helper"

describe "Adm projekt deletion", type: :request do
  let(:projekt) { create(:projekt) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(create(:administrator).user)
  end

  def delete_projekt
    delete adm_projekts_projekt_path(projekt)

    expect(response).to redirect_to adm_projekts_root_path
    expect(Projekt.exists?(projekt.id)).to be false
  end

  context "with a budget that a poll is linked to" do
    let(:budget) { create(:budget_phase, projekt: projekt).reload.budget }

    it "removes the budget and hides a poll of the same projekt" do
      poll = create(:poll, budget: budget, projekt_phase: create(:voting_phase, projekt: projekt))

      delete_projekt

      expect(Budget.exists?(budget.id)).to be false
      expect(Poll.with_hidden.find(poll.id)).to have_attributes(budget_id: nil, hidden?: true)
    end

    it "keeps a poll of another projekt without its budget" do
      poll = create(:poll, budget: budget)

      delete_projekt

      expect(poll.reload).to have_attributes(budget_id: nil, hidden?: false)
    end

    it "releases a poll that was hidden before" do
      poll = create(:poll, budget: budget).tap(&:hide)

      delete_projekt

      expect(Poll.with_hidden.find(poll.id).budget_id).to be nil
    end
  end

  context "with a form that has follow-up letters" do
    let(:formular) { create(:formular_phase, projekt: projekt).formular }
    let(:letter) { FormularFollowUpLetter.create!(formular: formular, subject: "Subject", body: "Body") }

    before do
      FormularFollowUpLetterRecipient.create!(
        formular_follow_up_letter: letter, formular_answer: formular.formular_answers.create!(answers: {})
      )
    end

    it "removes answers, letters and recipients" do
      delete_projekt

      expect(FormularAnswer.where(formular_id: formular.id)).to be_empty
      expect(FormularFollowUpLetter.exists?(letter.id)).to be false
      expect(FormularFollowUpLetterRecipient.where(formular_follow_up_letter_id: letter.id)).to be_empty
    end

    it "removes a letter that was sent together with its send log" do
      letter.update!(sent_at: Time.zone.today)
      EmailActivity.log("anna@consul.dev", letter)

      delete_projekt

      expect(FormularFollowUpLetter.exists?(letter.id)).to be false
      expect(EmailActivity.where(actionable: letter)).to be_empty
    end
  end

  context "with sentiments" do
    def sentiment_of(phase)
      phase.sentiments.create!(name: "Positive")
    end

    it "releases visible and hidden proposals" do
      phase = create(:proposal_phase, projekt: projekt)
      sentiment = sentiment_of(phase)
      visible = create(:proposal, projekt_phase: phase, sentiment: sentiment)
      hidden = create(:proposal, projekt_phase: phase, sentiment: sentiment).tap(&:hide)

      delete_projekt

      expect(Sentiment.exists?(sentiment.id)).to be false
      expect(Proposal.with_hidden.find(visible.id).sentiment_id).to be nil
      expect(Proposal.with_hidden.find(hidden.id).sentiment_id).to be nil
    end

    it "releases hidden debates" do
      phase = create(:notification_debate_phase, projekt: projekt)
      debate = Debate.new(title: "Debate", description: "Text", author: create(:user),
                          projekt_phase: phase, sentiment: sentiment_of(phase))
      debate.save!(validate: false)
      debate.hide

      delete_projekt

      expect(Debate.with_hidden.find(debate.id).sentiment_id).to be nil
    end

    it "releases budget investments" do
      phase = create(:budget_phase, projekt: projekt).reload
      group = phase.budget.group || create(:budget_group, budget: phase.budget)
      heading = phase.budget.heading || create(:budget_heading, group: group)
      investment = create(:budget_investment, heading: heading, sentiment: sentiment_of(phase))

      delete_projekt

      expect(Budget::Investment.with_hidden.find(investment.id).sentiment_id).to be nil
    end
  end
end

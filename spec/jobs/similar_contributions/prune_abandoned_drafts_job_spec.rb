require "rails_helper"

describe SimilarContributions::PruneAbandonedDraftsJob do
  def draft(factory, age: 25.hours, **columns)
    create(factory).tap do |record|
      record.update_columns({ draft: true, published_at: nil, created_at: age.ago }.merge(columns))
    end
  end

  def exists?(record)
    record.class.unscope(where: :draft).exists?(record.id)
  end

  %i[proposal budget_investment].each do |factory|
    describe "for a #{factory}" do
      it "deletes a draft parked by the similarity check once it is a day old" do
        record = draft(factory, similar_contributions_check_status: "pending")

        described_class.perform_now

        expect(exists?(record)).to be false
      end

      it "deletes a draft the AI flow generated once it is a day old" do
        record = draft(factory, ai_idea_text: "Ein Spielplatz am Fluss")

        described_class.perform_now

        expect(exists?(record)).to be false
      end

      it "keeps a draft younger than a day" do
        record = draft(factory, age: 23.hours, similar_contributions_check_status: "pending")

        described_class.perform_now

        expect(exists?(record)).to be true
      end

      it "keeps a draft the citizen saved on purpose, without a check status or AI text" do
        record = draft(factory)

        described_class.perform_now

        expect(exists?(record)).to be true
      end

      it "does not count an empty AI text as an AI draft" do
        record = draft(factory, ai_idea_text: "")

        described_class.perform_now

        expect(exists?(record)).to be true
      end

      it "keeps a published record even if it carries a check status" do
        record = create(factory)
        record.update_columns(created_at: 25.hours.ago, similar_contributions_check_status: "completed")

        described_class.perform_now

        expect(exists?(record)).to be true
      end
    end
  end

  it "prunes both kinds in one run" do
    proposal = draft(:proposal, similar_contributions_check_status: "failed")
    investment = draft(:budget_investment, similar_contributions_check_status: "failed")

    described_class.perform_now

    expect([proposal, investment].map { |record| exists?(record) }).to all(be false)
  end

  describe "rake similar_contributions:prune_abandoned_drafts" do
    let(:task) { Rake::Task["similar_contributions:prune_abandoned_drafts"] }

    before { task.reenable }

    it "runs the job" do
      record = draft(:proposal, similar_contributions_check_status: "pending")

      task.invoke

      expect(exists?(record)).to be false
    end
  end
end

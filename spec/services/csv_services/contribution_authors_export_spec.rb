require "rails_helper"

describe "Author data in contribution exports" do
  let(:author) { create(:user, username: "erika", email: "erika@example.org") }
  let(:budget_author_column) { I18n.t("admin.budget_investments.index.list.author_username") }

  def parse(csv)
    CSV.parse(csv, col_sep: ";", headers: true)
  end

  def proposals_csv(proposal)
    CsvServices::ProposalsExporter.call(Proposal.where(id: proposal.id))
  end

  def investments_csv(investment)
    CsvServices::BudgetInvestmentsExporter.call(Budget::Investment.where(id: investment.id), "example.org")
  end

  def ideas_csv(idea)
    CsvServices::IdeasExporter.call(Idea.where(id: idea.id))
  end

  describe "proposals" do
    let(:proposal) { create(:proposal, author: author) }

    it "names the author by username and leaves the email address out" do
      csv = proposals_csv(proposal)

      expect(parse(csv).first["author_username"]).to eq "erika"
      expect(csv).not_to include "erika@example.org"
    end

    it "guards a username that starts like a spreadsheet formula" do
      author.update_columns(username: "=SUM(A1:A9)")

      expect(parse(proposals_csv(proposal)).first["author_username"]).to eq "^SUM(A1:A9)"
    end
  end

  describe "budget investments" do
    let(:investment) { create(:budget_investment, author: author) }

    it "names the author by username and leaves the email address out" do
      csv = investments_csv(investment)

      expect(parse(csv).first[budget_author_column]).to eq "erika"
      expect(csv).not_to include "erika@example.org"
    end

    it "guards a username that starts like a spreadsheet formula" do
      author.update_columns(username: "=SUM(A1:A9)")

      expect(parse(investments_csv(investment)).first[budget_author_column]).to eq "^SUM(A1:A9)"
    end

    it "leaves every other column unchanged when guarding the username" do
      plain = parse(investments_csv(investment)).first.to_h
      author.update_columns(username: "=SUM(A1:A9)")
      guarded = parse(investments_csv(investment)).first.to_h

      expect(guarded.except(budget_author_column)).to eq plain.except(budget_author_column)
    end
  end

  describe "ideas" do
    let(:idea) { create(:idea, author: author) }

    it "names the author by username and leaves the email address out" do
      csv = ideas_csv(idea)

      expect(parse(csv).first["Autor"]).to eq "erika"
      expect(csv).not_to include "erika@example.org"
    end

    it "guards a username that starts like a spreadsheet formula" do
      author.update_columns(username: "=SUM(A1:A9)")

      expect(parse(ideas_csv(idea)).first["Autor"]).to eq "^SUM(A1:A9)"
    end
  end
end

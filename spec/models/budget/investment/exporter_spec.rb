require "rails_helper"

describe Budget::Investment::Exporter do
  let(:author) { create(:user, username: "erika") }
  let(:investment) { create(:budget_investment, author: author, title: "Neuer Spielplatz") }

  def export
    csv = described_class.new(Budget::Investment.where(id: investment.id)).to_csv
    CSV.parse(csv, col_sep: ";", headers: true).first
  end

  def author_column
    I18n.t("admin.budget_investments.index.list.author_username")
  end

  def title_column
    I18n.t("admin.budget_investments.index.list.title")
  end

  it "guards a title and a username that start like a spreadsheet formula" do
    investment.translations.update_all(title: "=SUM(A1:A9)")
    author.update_columns(username: "@erika")

    expect(export[title_column]).to eq "^SUM(A1:A9)"
    expect(export[author_column]).to eq "^erika"
  end

  it "exports any other title and username unchanged" do
    expect(export[title_column]).to eq "Neuer Spielplatz"
    expect(export[author_column]).to eq "erika"
  end
end

require "rails_helper"

describe CsvServices::CommentsExporter do
  let(:author) { create(:user, username: "erika", email: "erika@example.org") }

  def export(*comments)
    CSV.parse(described_class.call(comments), col_sep: ";", headers: true)
  end

  it "exports the username, the user id and the email address of the author" do
    comment = create(:comment, user: author, body: "Gute Idee")

    row = export(comment).first

    expect(row["body"]).to eq "Gute Idee"
    expect(row["author_username"]).to eq "erika"
    expect(row["author_user_id"]).to eq author.id.to_s
    expect(row["author_email"]).to eq "erika@example.org"
  end

  it "names the projekt the comment belongs to" do
    comment = create(:comment, user: author)

    expect(export(comment).first["related_projekt"]).to eq comment.commentable.projekt.name
  end

  it "exports the day the comment was written" do
    comment = create(:comment, user: author)

    expect(export(comment).first["created_at"]).to eq comment.created_at.strftime("%d.%m.%Y")
  end

  it "guards a comment that starts like a spreadsheet formula" do
    comment = create(:comment, user: author, body: "=SUM(A1:A9)")

    expect(export(comment).first["body"]).to eq "^SUM(A1:A9)"
  end
end

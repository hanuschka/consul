require "rails_helper"

describe CsvJobs::CommentsJob do
  let(:admin) { create(:administrator).user }
  let(:proposal) { create(:proposal) }
  let(:file_name) { "proposals_comments_2026-03-04-09:30.csv" }

  around do |example|
    travel_to(Time.zone.local(2026, 3, 4, 9, 30)) { example.run }
  end

  before { ActionMailer::Base.deliveries.clear }

  def mailed_attachment
    mail = ActionMailer::Base.deliveries.last
    expect(mail.to).to eq [admin.email]
    mail.attachments.first
  end

  def mailed_csv
    mailed_attachment.body.decoded.force_encoding("UTF-8")
  end

  it "mails the chosen comments, named after the commentable and the minute" do
    chosen = create(:comment, commentable: proposal, body: "Mehr Bänke im Park")
    other = create(:comment, commentable: proposal, body: "Etwas ganz anderes")

    described_class.perform_now(admin.id, [chosen.id], "proposals")

    expect(mailed_attachment.filename).to eq file_name
    expect(mailed_csv).to include "Mehr Bänke im Park"
    expect(mailed_csv).not_to include other.body
  end

  it "mails a semicolon separated file with a header row and every field quoted" do
    comment = create(:comment, commentable: proposal)

    described_class.perform_now(admin.id, [comment.id], "proposals")

    header, row = mailed_csv.lines
    expect(header).to start_with '"ID";"body";"cached_votes_total"'
    expect(row).to start_with %("#{comment.id}";)
  end

  it "puts the newest comment first" do
    older = create(:comment, commentable: proposal, body: "Alter Beitrag", created_at: 2.days.ago)
    newer = create(:comment, commentable: proposal, body: "Neuer Beitrag", created_at: 1.hour.ago)

    described_class.perform_now(admin.id, [older.id, newer.id], "proposals")

    expect(mailed_csv.index("Neuer Beitrag")).to be < mailed_csv.index("Alter Beitrag")
  end

  it "leaves no file of the export on the server" do
    comment = create(:comment, commentable: proposal)

    described_class.perform_now(admin.id, [comment.id], "proposals")

    expect(File.exist?(Rails.root.join("tmp", file_name))).to be false
  end

  it "fails for an unknown exporting user without mailing anything" do
    comment = create(:comment, commentable: proposal)

    expect { described_class.perform_now(0, [comment.id], "proposals") }
      .to raise_error(ActiveRecord::RecordNotFound)

    expect(ActionMailer::Base.deliveries).to be_empty
  end
end

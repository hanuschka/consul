require "rails_helper"

describe CsvJobs::CommentsJob do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:proposal) { create(:proposal) }
  let(:file_name) { "proposals_comments_2026-03-04-09:30.csv" }
  let(:file) { Rails.root.join("tmp", file_name) }

  around do |example|
    travel_to(Time.zone.local(2026, 3, 4, 9, 30)) { example.run }
  end

  after { FileUtils.rm_f(file) }

  it "writes the chosen comments into tmp, named after the commentable and the minute" do
    chosen = create(:comment, commentable: proposal, body: "Mehr Bänke im Park")
    other = create(:comment, commentable: proposal, body: "Etwas ganz anderes")

    described_class.perform_now(admin.id, [chosen.id], "proposals")

    csv = File.read(file)
    expect(csv).to include "Mehr Bänke im Park"
    expect(csv).not_to include other.body
  end

  it "writes a semicolon separated file with a header row and every field quoted" do
    comment = create(:comment, commentable: proposal)

    described_class.perform_now(admin.id, [comment.id], "proposals")

    header, row = File.read(file).lines
    expect(header).to start_with '"ID";"body";"cached_votes_total"'
    expect(row).to start_with %("#{comment.id}";)
  end

  it "puts the newest comment first" do
    older = create(:comment, commentable: proposal, body: "Alter Beitrag", created_at: 2.days.ago)
    newer = create(:comment, commentable: proposal, body: "Neuer Beitrag", created_at: 1.hour.ago)

    described_class.perform_now(admin.id, [older.id, newer.id], "proposals")

    expect(File.read(file).index("Neuer Beitrag")).to be < File.read(file).index("Alter Beitrag")
  end

  it "mails the exporting user the file as an attachment" do
    comment = create(:comment, commentable: proposal)

    expect { described_class.perform_now(admin.id, [comment.id], "proposals") }
      .to have_enqueued_mail(Mailer, :file_ready)
      .with(admin, file_name, "tmp/#{file_name}")
  end

  it "fails for an unknown exporting user without writing a file" do
    comment = create(:comment, commentable: proposal)

    expect { described_class.perform_now(0, [comment.id], "proposals") }
      .to raise_error(ActiveRecord::RecordNotFound)

    expect(File.exist?(file)).to be false
  end
end

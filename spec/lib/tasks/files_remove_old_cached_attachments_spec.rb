require "rails_helper"

describe "files:remove_old_cached_attachments" do
  include ActiveJob::TestHelper

  let(:task) { Rake::Task["files:remove_old_cached_attachments"] }

  before { task.reenable }

  def blob(filename, created_at:)
    ActiveStorage::Blob.create_and_upload!(io: StringIO.new("content"), filename: filename).tap do |blob|
      blob.update_columns(created_at: created_at)
    end
  end

  it "purges blobs without an attachment that are more than a day old" do
    old = blob("old.txt", created_at: 2.days.ago)

    perform_enqueued_jobs { task.invoke }

    expect(ActiveStorage::Blob.exists?(old.id)).to be false
  end

  it "keeps recent unattached blobs" do
    recent = blob("recent.txt", created_at: 1.hour.ago)

    perform_enqueued_jobs { task.invoke }

    expect(ActiveStorage::Blob.exists?(recent.id)).to be true
  end

  it "keeps old blobs that are attached to a record" do
    attached = blob("attached.txt", created_at: 2.days.ago)
    ProjektImport.create!(user: create(:user)).source_files.attach(attached)

    perform_enqueued_jobs { task.invoke }

    expect(ActiveStorage::Blob.exists?(attached.id)).to be true
  end
end

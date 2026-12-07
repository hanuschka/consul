require "rails_helper"

describe "files:remove_expired_exports" do
  let(:task) { Rake::Task["files:remove_expired_exports"] }
  let(:user_export) { Rails.root.join("tmp/csv_exports/users_1_2026-03-04.csv") }
  let(:comment_export) { Rails.root.join("tmp/proposals_comments_2026-03-04-09:30.csv") }
  let(:streets_export) { Rails.root.join("tmp/poll_question_1_answers_streets_2026-03-04-09-30.csv") }
  let(:other_file) { Rails.root.join("tmp/spec_other_file.csv") }

  before { task.reenable }

  after { [user_export, comment_export, streets_export, other_file].each { |file| FileUtils.rm_f(file) } }

  def write(file, age:)
    FileUtils.mkdir_p(file.dirname)
    File.write(file, "content")
    File.utime(age.ago.to_time, age.ago.to_time, file)
  end

  it "removes export files that are more than 24 hours old" do
    [user_export, comment_export, streets_export].each { |file| write(file, age: 25.hours) }

    task.invoke

    expect([user_export, comment_export, streets_export].map { |file| File.exist?(file) }).to all(be false)
  end

  it "keeps a user export within its 24 hours" do
    write(user_export, age: 23.hours)

    task.invoke

    expect(File.exist?(user_export)).to be true
  end

  it "leaves other files in tmp alone" do
    write(other_file, age: 25.hours)

    task.invoke

    expect(File.exist?(other_file)).to be true
  end
end

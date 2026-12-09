require "rails_helper"

describe CsvJobs::UsersJob do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:date) { Date.current.iso8601 }
  let(:file) { Rails.root.join("tmp/csv_exports/users_#{admin.id}_#{date}.csv") }
  let(:download_path) { Rails.application.routes.url_helpers.csv_download_adm_users_path(date: date) }

  after { FileUtils.rm_f(file) }

  it "writes the chosen users into a file named after the administrator and the day" do
    chosen = create(:user, email: "erika@example.org")
    create(:user, email: "max@example.org")

    described_class.perform_now(admin.id, [chosen.id], "https://beteiligung.example.org")

    expect(File.read(file)).to include "erika@example.org"
    expect(File.read(file)).not_to include "max@example.org"
  end

  it "mails the administrator a link to the download instead of the file" do
    expect { described_class.perform_now(admin.id, [admin.id], "https://beteiligung.example.org") }
      .to have_enqueued_mail(Mailer, :csv_download_ready)
      .with(admin, "https://beteiligung.example.org#{download_path}")
  end
end

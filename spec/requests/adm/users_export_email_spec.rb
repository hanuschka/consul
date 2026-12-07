require "rails_helper"

describe "Email with the user export of /adm", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:date) { Date.current.iso8601 }
  let(:download_url) { "http://www.example.com#{csv_download_adm_users_path(date: date)}" }

  after { FileUtils.rm_f(Rails.root.join("tmp/csv_exports/users_#{admin.id}_#{date}.csv")) }

  def request_export
    perform_enqueued_jobs(only: CsvJobs::UsersJob) { get adm_users_path(format: :csv) }
  end

  it "mails the administrator who asked for it a link to the file once it is ready" do
    login_as(admin)

    expect { request_export }
      .to have_enqueued_mail(Mailer, :csv_download_ready).with(admin, download_url).once

    expect(response).to redirect_to(adm_users_path)
    expect(flash[:notice]).to eq I18n.t("adm.users.index.csv_export_notice")
  end

  it "does not mail the other administrators" do
    other_admin = create(:administrator).user
    login_as(admin)

    expect { request_export }
      .not_to have_enqueued_mail(Mailer, :csv_download_ready).with(other_admin, anything)

    expect(response).to redirect_to(adm_users_path)
  end

  it "does not mail a projekt manager, who may not export users" do
    manager = create(:projekt_manager, :manage_all).user
    login_as(manager)

    expect { request_export }.not_to have_enqueued_mail(Mailer, :csv_download_ready)

    expect(response).to redirect_to(root_path)
  end
end

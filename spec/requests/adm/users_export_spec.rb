require "rails_helper"

describe "User export in /adm", type: :request do
  let(:admin) { create(:administrator).user }

  describe "requesting the export" do
    def request_export
      get adm_users_path(format: :csv)
    end

    it "queues the export for an administrator and returns to the user list" do
      citizen = create(:user)
      login_as(admin)

      expect { request_export }.to have_enqueued_job(CsvJobs::UsersJob)
        .with(admin.id, a_collection_containing_exactly(admin.id, citizen.id), "http://www.example.com")

      expect(response).to redirect_to(adm_users_path)
      expect(flash[:notice]).to eq I18n.t("adm.users.index.csv_export_notice")
    end

    it "includes blocked accounts, but no erased accounts and no guests" do
      blocked = create(:user)
      blocked.update_columns(hidden_at: Time.current)
      erased = create(:user)
      erased.update_columns(erased_at: Time.current, email: nil)
      guest = create(:user)
      guest.update_columns(guest: true)
      login_as(admin)

      expect { request_export }.to have_enqueued_job(CsvJobs::UsersJob)
        .with(admin.id, a_collection_containing_exactly(admin.id, blocked.id), anything)
    end

    it "is refused to a projekt manager who manages all projekts" do
      login_as(create(:projekt_manager, :manage_all).user)

      expect { request_export }.not_to have_enqueued_job(CsvJobs::UsersJob)
      expect(response).to redirect_to(root_path)
    end

    it "is refused to a citizen" do
      login_as(create(:user))

      expect { request_export }.not_to have_enqueued_job(CsvJobs::UsersJob)
      expect(response).to redirect_to(root_path)
    end
  end

  describe "download link" do
    let(:date) { Date.current.iso8601 }
    let(:file) { Rails.root.join("tmp/csv_exports/users_#{admin.id}_#{date}.csv") }
    let(:content) { "\"Id\";\"Email\"\n\"1\";\"erika@example.org\"\n" }

    before do
      FileUtils.mkdir_p(file.dirname)
      File.write(file, content)
    end

    after { FileUtils.rm_f(file) }

    it "gives the administrator who requested the export the file" do
      login_as(admin)

      get csv_download_adm_users_path(date: date)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "text/csv"
      expect(response.body).to eq content
    end

    it "lets the administrator download the file more than once within 24 hours" do
      login_as(admin)

      travel_to(23.hours.from_now) do
        2.times do
          get csv_download_adm_users_path(date: date)

          expect(response).to have_http_status(:ok)
          expect(response.body).to eq content
        end
      end
    end

    it "refuses the file once it is older than 24 hours" do
      login_as(admin)

      travel_to(25.hours.from_now) do
        get csv_download_adm_users_path(date: date)
      end

      expect(response).to redirect_to(adm_users_path)
      expect(flash[:alert]).to eq I18n.t("adm.users.csv_download.not_found")
    end

    it "does not give another administrator the file" do
      login_as(create(:administrator).user)

      get csv_download_adm_users_path(date: date)

      expect(response).to redirect_to(adm_users_path)
      expect(flash[:alert]).to eq I18n.t("adm.users.csv_download.not_found")
    end

    it "finds no file for a day without an export" do
      login_as(admin)

      get csv_download_adm_users_path(date: 1.day.ago.to_date.iso8601)

      expect(response).to redirect_to(adm_users_path)
      expect(flash[:alert]).to eq I18n.t("adm.users.csv_download.not_found")
    end

    it "rejects a date that is not a date" do
      login_as(admin)

      get csv_download_adm_users_path(date: "../users_#{admin.id}_#{date}")

      expect(response).to redirect_to(adm_users_path)
      expect(flash[:alert]).to eq I18n.t("adm.users.csv_download.not_found")
    end

    it "is refused to a citizen" do
      login_as(create(:user))

      get csv_download_adm_users_path(date: date)

      expect(response).to redirect_to(root_path)
      expect(response.body).not_to include "erika@example.org"
    end
  end
end

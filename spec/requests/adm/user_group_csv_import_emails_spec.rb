require "rails_helper"

describe "Email after importing users into a user group in /adm", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:group_value) { create(:individual_group_value) }
  let(:individual_group) { group_value.individual_group }
  let(:csv_source) { Rails.root.join("tmp", "user_group_import_emails_spec.csv") }
  let(:txt_source) { Rails.root.join("tmp", "user_group_import_emails_spec.txt") }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    File.write(csv_source, "email\nerika@example.org\nn/a\n")
    File.write(txt_source, "email\nerika@example.org\n")
  end

  after do
    FileUtils.rm_f(csv_source)
    FileUtils.rm_f(txt_source)
  end

  def upload(file)
    post add_from_csv_adm_individual_group_value_path(individual_group, group_value),
         params: { file: file && Rack::Test::UploadedFile.new(file, "text/csv") }
  end

  def import_mail_to(user)
    have_enqueued_mail(Mailer, :individual_group_value_users_added).with(user.id, group_value.id)
  end

  it "mails the uploader once the background import has run" do
    login_as(admin)
    erika = create(:user, email: "erika@example.org")

    expect { upload(csv_source) }.to have_enqueued_job(CsvJobs::AddUsersToIndividualGroupValues)
    expect { perform_enqueued_jobs(only: CsvJobs::AddUsersToIndividualGroupValues) }.to import_mail_to(admin)

    expect(group_value.reload.users).to eq [erika]
  end

  it "does not mail at the upload itself, only after the import" do
    login_as(admin)

    expect { upload(csv_source) }.not_to have_enqueued_mail(Mailer, :individual_group_value_users_added)

    expect(response).to redirect_to(adm_individual_group_value_path(individual_group, group_value))
    expect(flash[:notice]).to include I18n.t("adm.individual_group_values.add_from_csv.skipped_invalid", count: 1)
  end

  it "rejects a file without an email column at the upload instead of queuing an import" do
    login_as(admin)
    File.write(csv_source, "Mail\nerika@example.org\n")

    expect { upload(csv_source) }.not_to have_enqueued_job(CsvJobs::AddUsersToIndividualGroupValues)

    expect(flash[:alert]).to eq I18n.t("adm.individual_group_values.add_from_csv.missing_column")
  end

  it "sends nothing when no file was chosen" do
    login_as(admin)

    expect { upload(nil) }.not_to have_enqueued_job(CsvJobs::AddUsersToIndividualGroupValues)
    expect { perform_enqueued_jobs }.not_to have_enqueued_mail(Mailer, :individual_group_value_users_added)

    expect(flash[:alert]).to eq I18n.t("adm.individual_group_values.add_from_csv.no_file")
  end

  it "sends nothing for a file that is not a CSV file" do
    login_as(admin)

    expect { upload(txt_source) }.not_to have_enqueued_job(CsvJobs::AddUsersToIndividualGroupValues)
    expect { perform_enqueued_jobs }.not_to have_enqueued_mail(Mailer, :individual_group_value_users_added)

    expect(flash[:alert]).to eq I18n.t("adm.individual_group_values.add_from_csv.invalid_format")
  end

  it "sends nothing when somebody without the permission uploads a file" do
    login_as(create(:user))

    expect { upload(csv_source) }.not_to have_enqueued_job(CsvJobs::AddUsersToIndividualGroupValues)
    expect { perform_enqueued_jobs }.not_to have_enqueued_mail(Mailer, :individual_group_value_users_added)

    expect(group_value.reload.users).to be_empty
  end
end

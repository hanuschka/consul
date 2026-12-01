require "rails_helper"

describe CsvJobs::AddUsersToIndividualGroupValues do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:group_value) { create(:individual_group_value) }
  let(:csv_path) { Rails.root.join("tmp", "group_value_users_spec.csv").to_s }

  after { FileUtils.rm_f(csv_path) }

  def write_csv(*emails)
    File.write(csv_path, "email\n#{emails.join("\n")}\n")
  end

  it "adds registered users from the file to the group value" do
    erika = create(:user, email: "erika@example.org")
    write_csv("erika@example.org")

    described_class.perform_now(admin.id, group_value.id, csv_path)

    expect(group_value.reload.users).to eq [erika]
    expect(group_value.auto_join_emails).to be_empty
  end

  it "remembers an address nobody registered with yet, so the user joins on sign-up" do
    write_csv("neu@example.org")

    described_class.perform_now(admin.id, group_value.id, csv_path)

    expect(group_value.reload.users).to be_empty
    expect(group_value.auto_join_emails).to eq ["neu@example.org"]
  end

  it "ignores case and surrounding blanks in the addresses" do
    erika = create(:user, email: "erika@example.org")
    write_csv("  Erika@Example.org ")

    described_class.perform_now(admin.id, group_value.id, csv_path)

    expect(group_value.reload.users).to eq [erika]
  end

  it "does not add a user twice" do
    erika = create(:user, email: "erika@example.org")
    group_value.users << erika
    write_csv("erika@example.org", "erika@example.org")

    described_class.perform_now(admin.id, group_value.id, csv_path)

    expect(group_value.reload.users).to eq [erika]
  end

  it "skips blank lines" do
    write_csv("neu@example.org", "", "  ")

    described_class.perform_now(admin.id, group_value.id, csv_path)

    expect(group_value.reload.auto_join_emails).to eq ["neu@example.org"]
  end

  it "mails the administrator that the users were added" do
    write_csv("neu@example.org")

    expect { described_class.perform_now(admin.id, group_value.id, csv_path) }
      .to have_enqueued_mail(Mailer, :individual_group_value_users_added)
      .with(admin.id, group_value.id)
  end

  it "still sends the mail when the file does not exist and nothing was added" do
    expect do
      described_class.perform_now(admin.id, group_value.id, Rails.root.join("tmp", "gibt_es_nicht.csv").to_s)
    end.to have_enqueued_mail(Mailer, :individual_group_value_users_added)

    expect(group_value.reload.users).to be_empty
  end

  it "fails for an unknown group value" do
    expect { described_class.perform_now(admin.id, 0, csv_path) }.to raise_error(ActiveRecord::RecordNotFound)
  end
end

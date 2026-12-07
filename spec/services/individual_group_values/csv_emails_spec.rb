require "rails_helper"

describe IndividualGroupValues::CsvEmails do
  let(:path) { Rails.root.join("tmp", "individual_group_value_csv_emails_spec.csv").to_s }

  after { FileUtils.rm_f(path) }

  def emails_from(content)
    File.write(path, content)
    described_class.call(path)
  end

  it "reads the addresses below the header named in the upload hint" do
    result = emails_from("Email\nerika@example.org\nmax@example.org\n")

    expect(result.emails).to eq ["erika@example.org", "max@example.org"]
    expect(result.error).to be_nil
  end

  it "also reads a column named E-Mail" do
    expect(emails_from("E-Mail\nerika@example.org\n").emails).to eq ["erika@example.org"]
  end

  it "normalizes and deduplicates the addresses" do
    result = emails_from("Email\n  Erika@Example.org \nerika@example.org\n")

    expect(result.emails).to eq ["erika@example.org"]
  end

  it "skips and counts entries that are not email addresses" do
    result = emails_from("Email\nerika@example.org\nn/a\nmax.mustermann\n")

    expect(result.emails).to eq ["erika@example.org"]
    expect(result.invalid_count).to eq 2
    expect(result.error).to be_nil
  end

  it "reports a file without an email column" do
    result = emails_from("Name\nErika\n")

    expect(result.error).to eq :missing_column
    expect(result.emails).to be_empty
  end

  it "reports a file whose email column holds no valid address" do
    result = emails_from("Email\nn/a\n")

    expect(result.error).to eq :no_valid_address
    expect(result.invalid_count).to eq 1
  end

  it "reports a file with a header and no rows" do
    expect(emails_from("Email\n").error).to eq :no_valid_address
  end
end

require "rails_helper"

describe CsvColumn do
  let(:path) { Rails.root.join("tmp", "csv_column_spec.csv").to_s }

  after { FileUtils.rm_f(path) }

  def read(content, headers: ["Email"])
    File.binwrite(path, content)
    described_class.read(path, headers: headers)
  end

  it "finds the column whatever the letter case of the header" do
    %w[Email email EMAIL eMail].each do |header|
      expect(read("#{header}\nerika@example.org\n").values).to eq ["erika@example.org"]
    end
  end

  it "takes the first of several headers the file has" do
    result = read("E-Mail,Email\nerika@example.org,max@example.org\n", headers: ["Email", "E-Mail"])

    expect(result.values).to eq ["max@example.org"]
  end

  it "ignores blanks around the header" do
    expect(read(" Email \nerika@example.org\n").values).to eq ["erika@example.org"]
  end

  it "reads a file that starts with a byte order mark" do
    expect(read("\uFEFFEmail\nerika@example.org\n").values).to eq ["erika@example.org"]
  end

  it "reads semicolon separated files as saved by a German Excel" do
    result = read("Name;Email\nErika;erika@example.org\n")

    expect(result.values).to eq ["erika@example.org"]
  end

  it "reads comma separated files with several columns" do
    expect(read("Name,Email\nErika,erika@example.org\n").values).to eq ["erika@example.org"]
  end

  it "reads Windows-1252 encoded files" do
    result = read("Name;Email\nJürgen;juergen@example.org\n".encode("Windows-1252"))

    expect(result.error).to be_nil
    expect(result.values).to eq ["juergen@example.org"]
  end

  it "leaves out empty cells" do
    expect(read("Name,Email\nErika,\nMax,max@example.org\n").values).to eq ["max@example.org"]
  end

  it "reports a missing column" do
    result = read("Mail\nerika@example.org\n")

    expect(result.error).to eq :missing_column
    expect(result.values).to be_empty
  end

  it "reports a file that cannot be parsed" do
    expect(read("Email\n\"erika@example.org\n").error).to eq :unreadable
  end

  it "reports a file that does not exist" do
    result = described_class.read(Rails.root.join("tmp", "gibt_es_nicht.csv").to_s, headers: ["Email"])

    expect(result.error).to eq :unreadable
  end
end

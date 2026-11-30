require "rails_helper"

describe Verifications::CreateXML do
  let(:exchange_dir) { Dir.mktmpdir }
  let(:user) do
    create(:user, first_name: "Erika", last_name: "Muster", date_of_birth: Date.new(1980, 5, 1),
                  plz: "96047", street_name: "Maxplatz", street_number: "1", city_name: "Bamberg",
                  document_type: "card")
  end

  around do |example|
    secrets = Rails.application.secrets
    previous = { bam_xml_dir: secrets[:bam_xml_dir], bam_xml_code_dir: secrets[:bam_xml_code_dir] }
    secrets[:bam_xml_dir] = "#{exchange_dir}/"
    secrets[:bam_xml_code_dir] = "#{exchange_dir}/"
    example.run
  ensure
    previous.each { |key, value| secrets[key] = value }
    FileUtils.remove_entry(exchange_dir)
  end

  before { set_setting("feature.melderegister", nil) }

  def written_file(pattern)
    files = Dir[File.join(exchange_dir, pattern)]
    expect(files.size).to eq 1
    files.first
  end

  def request_in(path)
    Nokogiri::XML(File.read(path)).at_xpath("request")
  end

  describe "asking the register about a Bamberg citizen" do
    let(:answer_job) { double("answer job", perform_later: true) }

    before do
      allow(CheckUserVerificationRequestJob).to receive(:set).with(wait: 15.seconds).and_return(answer_job)
    end

    it "writes a request with name, birth date, postcode and the last digits of the identity card" do
      described_class.create_verification_request(user.id, "1234")

      request = request_in(written_file("*_#{user.id}_RQ.xml"))
      expect(request[:id]).to eq user.id.to_s
      expect(request.at_xpath("vorname").text).to eq "Erika"
      expect(request.at_xpath("nachname").text).to eq "Muster"
      expect(request.at_xpath("geburtsdatum").text).to eq "01.05.1980"
      expect(request.at_xpath("plz").text).to eq "96047"
      expect(request.at_xpath("panr").text).to eq "1234"
      expect(request.at_xpath("rpnr")).to be_nil
    end

    it "sends the last digits of a passport as a passport number" do
      user.update_column(:document_type, "pass")

      described_class.create_verification_request(user.id, "9876")

      request = request_in(written_file("*_#{user.id}_RQ.xml"))
      expect(request.at_xpath("rpnr").text).to eq "9876"
      expect(request.at_xpath("panr")).to be_nil
    end

    it "reads the answer 15 seconds later from a file next to the request" do
      described_class.create_verification_request(user.id, "1234")

      request_path = written_file("*_#{user.id}_RQ.xml")
      expect(answer_job).to have_received(:perform_later).with(request_path.delete_suffix("RQ.xml"))
    end
  end

  describe "sending a code by letter" do
    before { user.update_column(:bam_letter_verification_code, 12_345_678) }

    it "writes the postal address and the code for the letter" do
      described_class.create_verification_letter(user)

      letter = request_in(written_file("*_#{user.id}.xml"))
      expect(letter[:id]).to eq user.id.to_s
      expect(letter.at_xpath("strasse").text).to eq "Maxplatz"
      expect(letter.at_xpath("hausnummer").text).to eq "1"
      expect(letter.at_xpath("plz").text).to eq "96047"
      expect(letter.at_xpath("stadt").text).to eq "Bamberg"
      expect(letter.at_xpath("letter_verification_code").text).to eq "12345678"
    end

    it "tells the user by email that the code comes by post" do
      expect { described_class.create_verification_letter(user) }
        .to change { ActionMailer::Base.deliveries.count }.by(1)

      mail = ActionMailer::Base.deliveries.last
      expect(mail.to).to eq [user.email]
      expect(mail.subject).to eq I18n.t("custom.sign_up.mailer.residence_confirmation_code.subject", locale: :de)
    end
  end

  describe "asking the register from a polling station" do
    it "writes a request without a user and names the poll officer in the file name" do
      residence = double("residence", first_name: "Erika", last_name: "Muster", date_of_birth: Date.new(1980, 5, 1),
                                      postal_code: "96047", document_type: "card", officer: double(id: 7))

      prefix = described_class.create_verification_request_in_booth(residence, "1234")

      expect(prefix).to end_with "_poll_officer_7_"
      request = request_in("#{prefix}RQ.xml")
      expect(request[:id]).to be_nil
      expect(request.at_xpath("geburtsdatum").text).to eq "01.05.1980"
      expect(request.at_xpath("panr").text).to eq "1234"
    end
  end
end

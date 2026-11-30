require "rails_helper"

describe Verifications::CheckXML do
  let(:exchange_dir) { Dir.mktmpdir }
  let(:person) do
    { first_name: "Erika", last_name: "Muster", date_of_birth: Date.new(1980, 5, 1), plz: "96047" }
  end
  let(:user) { create(:user, **person, document_type: "card") }

  after { FileUtils.remove_entry(exchange_dir) }

  before { set_setting("feature.melderegister", nil) }

  def answer(id: nil, kombi:, **fields)
    checks = { vorname: "true", nachname: "true", plz: "true", geburtsdatum: "true", art: "true" }.merge(fields)
    prefix = File.join(exchange_dir, "20261127090000000_#{id || 'booth'}_")
    body = checks.map { |name, value| "<#{name}>#{value}</#{name}>" }.join
    id_attribute = id ? %( id="#{id}") : ""
    File.write("#{prefix}AN.xml", %(<?xml version="1.0"?><request#{id_attribute}><kombi>#{kombi}</kombi>#{body}</request>))
    prefix
  end

  describe "the answer for a registered user" do
    it "verifies the user and confirms it by email when the register finds them" do
      prefix = answer(id: user.id, kombi: "true")

      expect { described_class.check_verification_request(prefix) }
        .to change { ActionMailer::Base.deliveries.count }.by(1)

      expect(user.reload.verified_at).to be_present
      expect(ActionMailer::Base.deliveries.last.subject)
        .to eq I18n.t("custom.sign_up.mailer.residence_confirmed.subject", locale: :de)
    end

    it "stores a made-up document number that only tells identity card from passport" do
      passport_user = create(:user, **person, plz: "96049", document_type: "pass")

      described_class.check_verification_request(answer(id: user.id, kombi: "true"))
      described_class.check_verification_request(answer(id: passport_user.id, kombi: "true"))

      expect(user.reload.document_number).to eq "ABCD#{user.id}"
      expect(passport_user.reload.document_number).to eq "DCBA#{passport_user.id}"
    end

    it "names the fields that did not match in an email and leaves the user unverified" do
      prefix = answer(id: user.id, kombi: "false", vorname: "false", geburtsdatum: "false")

      expect(Mailer).to receive(:residence_not_confirmed).at_least(:once).with(user, %w[Vorname Geburtsdatum]).and_call_original

      described_class.check_verification_request(prefix)

      expect(user.reload.verified_at).to be_nil
    end

    it "names a mismatching type of residence and identity document number" do
      prefix = answer(id: user.id, kombi: "false", art: "false", panr: "false", rpnr: "false")

      expect(Mailer).to receive(:residence_not_confirmed).at_least(:once)
        .with(user, [a_string_starting_with("Wohnungsart"), "Dokumenten-ID", "Reisepass ID"]).and_call_original

      described_class.check_verification_request(prefix)
    end

    it "does not verify and sends nothing when another verified account is the same person" do
      other = create(:user, :verified, **person, email: "erika@example.org")
      other.update_column(:unique_stamp, other.prepare_unique_stamp)
      prefix = answer(id: user.id, kombi: "true")

      expect { described_class.check_verification_request(prefix) }
        .not_to change { ActionMailer::Base.deliveries.count }

      expect(user.reload.verified_at).to be_nil
    end

    it "fails without a result when the answer file is not there yet" do
      prefix = File.join(exchange_dir, "20261127090000000_#{user.id}_")

      expect { described_class.check_verification_request(prefix) }.to raise_error(Errno::ENOENT)
      expect(user.reload.verified_at).to be_nil
    end
  end

  describe "the answer at a polling station" do
    it "reports that no answer came" do
      prefix = File.join(exchange_dir, "20261127090000000_poll_officer_7_")

      expect(described_class.check_verification_request_in_booth(prefix)).to eq(result: "no_response")
    end

    it "reports a match" do
      expect(described_class.check_verification_request_in_booth(answer(kombi: "true")))
        .to eq(result: "true", errors: [])
    end

    it "reports a mismatch with the fields to correct" do
      prefix = answer(kombi: "false", nachname: "false", plz: "false", panr: "false")

      expect(described_class.check_verification_request_in_booth(prefix))
        .to eq(result: "false", errors: %i[last_name postal_code document_number])
    end
  end
end

require "rails_helper"

describe Mitmachbox::ErrorReporter do
  let(:uri) do
    URI("https://app.example.org/api/manage/v1/orgs/3/surveys/12/open-answers?search=Mein%20Nachbar&page=2")
  end
  let(:body) do
    { code: "boom", message: "Something broke", details: { text: "Mein Nachbar ist laut" } }.to_json
  end
  let(:response) do
    double("response", code: 500, body: body, request: double("request", uri: uri))
  end
  let(:sent) { {} }

  before do
    allow(described_class).to receive(:sentry_enabled?).and_return(true)
    allow(Sentry).to receive(:capture_message) { |message, **options| sent.merge!(options, message: message) }
    allow(Sentry).to receive(:capture_exception) { |error, **options| sent.merge!(options, exception: error) }
  end

  describe ".report_error" do
    it "sends only the platform's code and message of the answer, not its details" do
      described_class.report_error(response, context: "/surveys/12/open-answers")

      expect(sent[:extra][:response_code]).to eq "boom"
      expect(sent[:extra][:response_message]).to eq "Something broke"
      expect(sent[:extra].to_s).not_to include("Nachbar")
    end

    it "cuts a long message at 500 characters" do
      long = { code: "boom", message: "x" * 2000 }.to_json
      allow(response).to receive(:body).and_return(long)

      described_class.report_error(response, context: "/surveys/12")

      expect(sent[:extra][:response_message].length).to eq 500
    end

    it "sends only the size of an answer that is no JSON" do
      allow(response).to receive(:body).and_return("<html>Mein Nachbar</html>")

      described_class.report_error(response, context: "/surveys/12")

      expect(sent[:extra][:response_bytes]).to eq 25
      expect(sent[:extra].to_s).not_to include("Nachbar")
    end

    it "sends the endpoint without its query" do
      described_class.report_error(response, context: "/surveys/12/open-answers")

      expect(sent[:extra][:endpoint]).to eq(uri.to_s.split("?").first)
      expect(sent[:extra][:endpoint]).to end_with("/surveys/12/open-answers")
    end

    it "groups the errors of one endpoint into one issue, whatever the ids" do
      described_class.report_error(response, context: "/surveys/12/versions/5/translations/tr")

      expect(sent[:fingerprint]).to eq ["mitmachbox-api-error", "/surveys/:id/versions/:id/translations/tr"]
      expect(sent[:extra][:context]).to eq "/surveys/12/versions/5/translations/tr"
    end

    it "logs the endpoint without its query" do
      allow(Rails.logger).to receive(:error)

      described_class.report_error(response, context: "/surveys/12/open-answers")

      expect(Rails.logger).to have_received(:error).with(satisfy { |line| !line.include?("Nachbar") })
    end

    it "sends nothing for refusals the admin sees as a notice" do
      [404, 409, 422].each do |status|
        allow(response).to receive(:code).and_return(status)

        described_class.report_error(response, context: "/surveys/12")
      end

      expect(Sentry).not_to have_received(:capture_message)
    end
  end

  describe ".report_exception" do
    it "groups connection errors of one endpoint into one issue, whatever the ids" do
      described_class.report_exception(Net::ReadTimeout.new, context: "/projects/7/print-orders")

      expect(sent[:fingerprint]).to eq ["mitmachbox-api-error", "/projects/:id/print-orders"]
    end
  end

  describe ".path_template" do
    it "replaces numbers and UUIDs, and keeps words and language codes" do
      expect(described_class.path_template("/surveys/12/boxes/0b9f8c2e-3d4a-4f5b-9c6d-7e8f9a0b1c2d/wifi"))
        .to eq "/surveys/:id/boxes/:id/wifi"
      expect(described_class.path_template("oauth/token")).to eq "oauth/token"
    end
  end
end

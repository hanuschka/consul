require "rails_helper"

describe Mitmachbox::Client do
  let(:user) { instance_double(User, id: 5, name: "Ina Beispiel", email: "ina@example.org") }
  let(:client) { described_class.new(acting_user: user) }
  let(:ok_response) do
    instance_double(HTTParty::Response, code: 200, success?: true, parsed_response: { "ok" => true }, body: "{}")
  end
  let(:unauthorized) do
    instance_double(HTTParty::Response, code: 401, success?: false, parsed_response: {}, body: "")
  end

  before do
    allow(Mitmachbox).to receive_messages(base_url: "https://box.test", org_id: 4)
    allow(Mitmachbox::TokenProvider).to receive(:access_token).and_return("tok")
    allow(Mitmachbox::TokenProvider).to receive(:invalidate!)
  end

  describe "resource accessors" do
    it "exposes projects and print orders" do
      expect(client.projects).to be_a(Mitmachbox::Resources::Projects)
      expect(client.print_orders).to be_a(Mitmachbox::Resources::PrintOrders)
    end

    it "exposes time windows and Wi-Fi networks" do
      expect(client.windows).to be_a(Mitmachbox::Resources::Windows)
      expect(client.wifi_networks).to be_a(Mitmachbox::Resources::WifiNetworks)
    end

    it "exposes the instance page resources, memoized" do
      {
        running_surveys: Mitmachbox::Resources::RunningSurveys,
        response_activity: Mitmachbox::Resources::ResponseActivity,
        alerts: Mitmachbox::Resources::Alerts,
        loan_summary: Mitmachbox::Resources::LoanSummary,
        box_requests: Mitmachbox::Resources::BoxRequests,
        return_labels: Mitmachbox::Resources::ReturnLabels,
        dauertafel: Mitmachbox::Resources::Dauertafel,
        notification_settings: Mitmachbox::Resources::NotificationSettings
      }.each do |name, resource|
        expect(client.public_send(name)).to be_a(resource)
        expect(client.public_send(name)).to equal(client.public_send(name))
      end
    end

    it "exposes the reports, memoized" do
      expect(client.reports).to be_a(Mitmachbox::Resources::Reports)
      expect(client.reports).to equal(client.reports)
    end
  end

  describe "#get" do
    before { allow(described_class).to receive(:get).and_return(ok_response) }

    it "sends no acting headers on a plain read" do
      expect(client.get("/membership")).to eq({ "ok" => true })

      expect(described_class).to have_received(:get) do |url, **options|
        expect(url).to eq("https://box.test/api/manage/v1/orgs/4/membership")
        expect(options[:headers].keys).to contain_exactly("Authorization", "Accept")
      end
    end

    it "sends the acting headers on a read with acting: true" do
      client.get("/membership", acting: true)

      expect(described_class).to have_received(:get) do |_url, **options|
        expect(options[:headers]).to include(
          "Authorization" => "Bearer tok",
          "X-Acting-External-Id" => "5",
          "X-Acting-External-Name" => "Ina Beispiel",
          "X-Acting-External-Email" => "ina@example.org"
        )
        expect(options[:headers]).not_to have_key("Content-Type")
      end
    end

    it "raises on a read with acting: true without an acting user" do
      expect { described_class.new.get("/membership", acting: true) }
        .to raise_error(Mitmachbox::Error, /acting_user/)
      expect(described_class).not_to have_received(:get)
    end

    it "raises on an acting read of an anonymous client" do
      expect { described_class.new(anonymous: true).get("/membership", acting: true) }
        .to raise_error(Mitmachbox::Error, /acting_user/)
    end
  end

  describe "#get_raw acting" do
    let(:raw_response) { instance_double(HTTParty::Response, code: 200, success?: true, body: "BYTES") }

    before { allow(described_class).to receive(:get).and_return(raw_response) }

    it "sends the acting headers with acting: true" do
      expect(client.get_raw("/x", acting: true)).to eq("BYTES")

      expect(described_class).to have_received(:get) do |_url, **options|
        expect(options[:headers]).to include("X-Acting-External-Id" => "5")
      end
    end

    it "sends none by default" do
      client.get_raw("/x")

      expect(described_class).to have_received(:get) do |_url, **options|
        expect(options[:headers]).not_to have_key("X-Acting-External-Id")
      end
    end
  end

  describe "connection settings" do
    it "never lets Net::HTTP repeat a request on its own" do
      http = HTTParty::ConnectionAdapter.call(URI("https://box.test/x"), described_class.default_options)

      expect(http.max_retries).to eq(0)
    end

    it "keeps the class timeouts unless built with its own" do
      allow(described_class).to receive(:get).and_return(ok_response)
      client.get("/surveys/7")

      expect(described_class).to have_received(:get) do |_url, **options|
        expect(options).not_to have_key(:open_timeout)
        expect(options).not_to have_key(:read_timeout)
      end
    end

    it "uses the timeouts it was built with, unless a call asks for another" do
      allow(described_class).to receive(:get).and_return(ok_response)
      quick = described_class.new(open_timeout: 2, read_timeout: 5)
      quick.get("/surveys/7")
      quick.get_raw("/projects/7/tafel.png", read_timeout: 90)

      expect(described_class).to have_received(:get).twice
      expect(described_class).to have_received(:get)
        .with(anything, hash_including(open_timeout: 2, read_timeout: 5))
      expect(described_class).to have_received(:get)
        .with(anything, hash_including(open_timeout: 2, read_timeout: 90))
    end
  end

  describe "#get_raw" do
    let(:raw_response) { instance_double(HTTParty::Response, code: 200, success?: true, body: "PNGBYTES") }

    before { allow(described_class).to receive(:get).and_return(raw_response) }

    it "returns the body without a read timeout of its own by default" do
      expect(client.get_raw("/projects/7/tafel.png")).to eq("PNGBYTES")

      expect(described_class).to have_received(:get) do |url, **options|
        expect(url).to eq("https://box.test/api/manage/v1/orgs/4/projects/7/tafel.png")
        expect(options).not_to have_key(:read_timeout)
      end
    end

    it "waits as long as the caller asks for the answer" do
      client.get_raw("/projects/7/tafel.png", read_timeout: Mitmachbox::Client::DOWNLOAD_READ_TIMEOUT)

      expect(described_class).to have_received(:get) do |_url, **options|
        expect(options[:read_timeout]).to eq(90)
      end
    end
  end

  describe "#post" do
    before { allow(described_class).to receive(:post).and_return(ok_response) }

    it "keeps the default read timeout unless the caller asks for another" do
      client.post("/projects/7/print-orders", body: { kind: "tafel" })

      expect(described_class).to have_received(:post) do |_url, **options|
        expect(options).not_to have_key(:read_timeout)
        expect(options[:body]).to eq({ kind: "tafel" }.to_json)
      end
    end

    it "waits as long as the caller asks for the answer" do
      client.post("/projects/7/print-orders", body: { kind: "tafel" }, read_timeout: 150)

      expect(described_class).to have_received(:post) do |_url, **options|
        expect(options[:read_timeout]).to eq(150)
      end
    end

    it "raises a connection error when the answer does not come in time" do
      allow(described_class).to receive(:post).and_raise(Net::ReadTimeout)
      allow(Mitmachbox::ErrorReporter).to receive(:report_exception)

      expect { client.post("/projects/7/print-orders", body: {}, read_timeout: 150) }
        .to raise_error(Mitmachbox::ConnectionError)
    end
  end

  describe "#post_multipart" do
    let(:sent) { [] }

    def stub_post(*responses)
      queue = responses.dup

      allow(described_class).to receive(:post) do |url, **options|
        file = options[:body][:file]
        sent << {
          url: url, options: options, content: file.read,
          path: file.path, filename: file.original_filename, type: file.content_type
        }
        queue.shift
      end
    end

    def upload(io = StringIO.new("PDFDATA"), **extra)
      client.post_multipart("/projects/7/files", file: io, filename: "Mein Logo.png", content_type: "image/png", **extra)
    end

    it "posts the file as multipart with the acting headers and no Content-Type" do
      stub_post(ok_response)

      expect(upload(fields: { role: "asset" })).to eq({ "ok" => true })

      request = sent.first
      expect(request[:url]).to eq("https://box.test/api/manage/v1/orgs/4/projects/7/files")
      expect(request[:options][:multipart]).to be(true)
      expect(request[:options][:body][:role]).to eq("asset")
      expect(request[:content]).to eq("PDFDATA")
      expect(request[:filename]).to eq("Mein Logo.png")
      expect(request[:path]).to end_with(".png")
      expect(request[:type]).to eq("image/png")

      headers = request[:options][:headers]
      expect(headers).not_to have_key("Content-Type")
      expect(headers).to include(
        "Authorization" => "Bearer tok",
        "X-Acting-External-Id" => "5",
        "X-Acting-External-Name" => "Ina Beispiel",
        "X-Acting-External-Email" => "ina@example.org"
      )
    end

    it "waits up to 120 seconds for the answer" do
      stub_post(ok_response)

      upload

      expect(sent.first[:options][:read_timeout]).to eq(120)
    end

    it "retries once after a 401 with the file rewound" do
      stub_post(unauthorized, ok_response)

      upload

      expect(sent.size).to eq(2)
      expect(sent.pluck(:content)).to eq(%w[PDFDATA PDFDATA])
      expect(Mitmachbox::TokenProvider).to have_received(:invalidate!).once
    end

    it "raises the platform error on a failure" do
      failure = instance_double(
        HTTParty::Response, code: 422, success?: false, body: "{}", headers: {},
        parsed_response: { "code" => "tafel_format", "message" => "Format" }
      )
      stub_post(failure)
      allow(Mitmachbox::ErrorReporter).to receive(:report_error)

      expect { upload }.to raise_error(Mitmachbox::ValidationError) { |error|
        expect(error.api_code).to eq("tafel_format")
      }
    end

    it "needs an acting user" do
      expect do
        described_class.new.post_multipart(
          "/x", file: StringIO.new("a"), filename: "a.pdf", content_type: "application/pdf"
        )
      end.to raise_error(Mitmachbox::Error, /acting_user/)
    end

    it "wraps network errors" do
      allow(described_class).to receive(:post).and_raise(Net::ReadTimeout)
      allow(Mitmachbox::ErrorReporter).to receive(:report_exception)

      expect { upload }.to raise_error(Mitmachbox::ConnectionError)
    end

    it "drops path segments from the filename" do
      stub_post(ok_response)

      client.post_multipart("/x", file: StringIO.new("a"), filename: "../../evil.pdf", content_type: "application/pdf")

      expect(sent.first[:filename]).to eq("evil.pdf")
      expect(sent.first[:path]).to end_with(".pdf")
    end
  end
end

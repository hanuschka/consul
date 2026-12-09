require "rails_helper"

describe ApiRequestLogs::CreateAndPushJob do
  let(:api_client) { ApiClient.create!(name: "Mobile App", access_level: "public_data") }
  let(:remote_logs) { double("consul_api_request_logs", create: nil) }
  let(:dt_client) { double("DtApi::Client", consul_api_request_logs: remote_logs) }

  let(:attributes) do
    {
      http_method: "GET",
      request_path: "/api/projekts",
      full_url: "https://beteiligung.example.org/api/projekts?page=2",
      query_params: { "page" => "2" },
      body_params: {},
      response_status: 200,
      api_client_id: api_client.id,
      duration_ms: 12.5,
      db_runtime: 3.1,
      view_runtime: 0.4
    }
  end

  before do
    allow(Dt).to receive(:connected?).and_return(true)
    allow(DtApi::Client).to receive(:new).and_return(dt_client)
  end

  describe "the local log" do
    it "stores the request with all measured values" do
      expect { described_class.perform_now(**attributes) }.to change(ApiRequestLog, :count).by(1)

      log = ApiRequestLog.last
      expect(log).to have_attributes(
        http_method: "GET",
        request_path: "/api/projekts",
        full_url: "https://beteiligung.example.org/api/projekts?page=2",
        query_params: { "page" => "2" },
        response_status: 200,
        api_client_id: api_client.id,
        duration_ms: 12.5,
        db_runtime: 3.1,
        view_runtime: 0.4
      )
    end

    it "treats the three runtimes as optional" do
      described_class.perform_now(**attributes.except(:duration_ms, :db_runtime, :view_runtime))

      expect(ApiRequestLog.last).to have_attributes(duration_ms: nil, db_runtime: nil, view_runtime: nil)
    end

    it "accepts a request without a known API client" do
      described_class.perform_now(**attributes.merge(api_client_id: nil))

      expect(ApiRequestLog.last.api_client).to be_nil
    end
  end

  describe "the push to DT" do
    it "sends the stored log with the name of the API client and the creation time" do
      described_class.perform_now(**attributes)

      log = ApiRequestLog.last
      expect(remote_logs).to have_received(:create).with(
        http_method: "GET",
        request_path: "/api/projekts",
        full_url: "https://beteiligung.example.org/api/projekts?page=2",
        query_params: { "page" => "2" },
        body_params: {},
        response_status: 200,
        duration_ms: 12.5,
        db_runtime: 3.1,
        view_runtime: 0.4,
        consul_api_client_name: "Mobile App",
        logged_at: log.created_at.iso8601
      )
    end

    it "sends a nil client name when the API client is unknown" do
      described_class.perform_now(**attributes.merge(api_client_id: nil))

      expect(remote_logs).to have_received(:create).with(hash_including(consul_api_client_name: nil))
    end

    it "keeps the local log and pushes nothing while the instance is not connected to DT" do
      allow(Dt).to receive(:connected?).and_return(false)

      expect { described_class.perform_now(**attributes) }.to change(ApiRequestLog, :count).by(1)

      expect(DtApi::Client).not_to have_received(:new)
    end

    it "keeps the local log and logs the error when DT rejects the push" do
      allow(remote_logs).to receive(:create).and_raise(StandardError, "DT unreachable")
      allow(Rails.logger).to receive(:error)

      expect { described_class.perform_now(**attributes) }.to change(ApiRequestLog, :count).by(1)

      expect(Rails.logger).to have_received(:error).with(/Failed to push log \d+ to DT: DT unreachable/)
    end
  end

  describe "when the local log cannot be stored" do
    it "logs the error instead of raising and pushes nothing" do
      allow(Rails.logger).to receive(:error)

      expect { described_class.perform_now(**attributes.merge(http_method: "")) }.not_to raise_error

      expect(ApiRequestLog.count).to eq 0
      expect(remote_logs).not_to have_received(:create)
      expect(Rails.logger).to have_received(:error).with(/\[ApiRequestLog\] Failed to create\/push log: /)
    end
  end
end

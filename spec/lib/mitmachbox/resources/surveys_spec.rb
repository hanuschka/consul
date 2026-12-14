require "rails_helper"

# The bundle has no WebMock, so the HTTP layer is stubbed on the client class
# like in client_spec.rb. The real Mitmachbox::Client runs, so URL, verb, body,
# acting headers and the error mapping are all exercised.
describe Mitmachbox::Resources::Surveys do
  let(:user) { instance_double(User, id: 5, name: "Ina Beispiel", email: "ina@example.org") }
  let(:client) { Mitmachbox::Client.new(acting_user: user) }
  let(:surveys) { described_class.new(client) }
  let(:base) { "https://box.test/api/manage/v1/orgs/4" }
  let(:acting_headers) do
    {
      "Authorization" => "Bearer tok",
      "Accept" => "application/json",
      "X-Acting-External-Id" => "5",
      "X-Acting-External-Name" => "Ina Beispiel",
      "X-Acting-External-Email" => "ina@example.org"
    }
  end

  before do
    allow(Mitmachbox).to receive_messages(base_url: "https://box.test", org_id: 4)
    allow(Mitmachbox::TokenProvider).to receive(:access_token).and_return("tok")
    allow(Mitmachbox::ErrorReporter).to receive(:report_error)
  end

  def api_response(status, parsed = nil)
    instance_double(HTTParty::Response, code: status, success?: status < 300, parsed_response: parsed, body: parsed.to_json)
  end

  describe "#latest_drafts" do
    it "reads the newest drafts of the organisation, one page" do
      page = { "data" => [{ "id" => 9, "title" => "T" }], "meta" => {} }
      allow(Mitmachbox::Client).to receive(:get).and_return(api_response(200, page))

      expect(surveys.latest_drafts).to eq(page)

      expect(Mitmachbox::Client).to have_received(:get) do |url, **options|
        expect(url).to eq("#{base}/surveys")
        expect(options[:query]).to eq({ state: "draft", per_page: 50 })
      end
    end
  end

  describe "#start_round" do
    it "posts the title to the rounds path as the acting user and returns the new survey" do
      answer = { "id" => 42, "round_number" => 2, "previous_round_id" => 7, "series" => [] }
      allow(Mitmachbox::Client).to receive(:post).and_return(api_response(201, answer))

      expect(surveys.start_round(7, title: "Bürgerumfrage – Runde 2")).to eq(answer)

      expect(Mitmachbox::Client).to have_received(:post) do |url, **options|
        expect(url).to eq("#{base}/surveys/7/rounds")
        expect(JSON.parse(options[:body])).to eq({ "title" => "Bürgerumfrage – Runde 2" })
        expect(options[:headers]).to eq(acting_headers.merge("Content-Type" => "application/json"))
      end
    end

    it "percent-encodes the survey id" do
      allow(Mitmachbox::Client).to receive(:post).and_return(api_response(201, {}))

      surveys.start_round("1/../x", title: "T")

      expect(Mitmachbox::Client).to have_received(:post).with("#{base}/surveys/1%2F..%2Fx/rounds", any_args)
    end

    it "refuses a dot segment before any request" do
      allow(Mitmachbox::Client).to receive(:post)

      expect { surveys.start_round("..", title: "T") }.to raise_error(Mitmachbox::NotFoundError)
      expect(Mitmachbox::Client).not_to have_received(:post)
    end

    it "raises a ConflictError that carries the code and latest_round_id for round_exists" do
      body = { "code" => "round_exists", "message" => "later round", "details" => { "latest_round_id" => 99 } }
      allow(Mitmachbox::Client).to receive(:post).and_return(api_response(409, body))

      expect { surveys.start_round(7, title: "T") }.to raise_error(Mitmachbox::ConflictError) { |error|
        expect(error.api_code).to eq("round_exists")
        expect(error.details).to eq({ "latest_round_id" => 99 })
        expect(error.http_status).to eq(409)
      }
    end

    it "raises a ConflictError with the plain conflict code when no version is published" do
      body = { "code" => "conflict", "message" => "no published version" }
      allow(Mitmachbox::Client).to receive(:post).and_return(api_response(409, body))

      expect { surveys.start_round(7, title: "T") }.to raise_error(Mitmachbox::ConflictError) { |error|
        expect(error.api_code).to eq("conflict")
        expect(error.details).to be_nil
      }
    end

    it "raises a ForbiddenError for foreign_project" do
      allow(Mitmachbox::Client).to receive(:post).and_return(api_response(403, { "code" => "foreign_project" }))

      expect { surveys.start_round(7, title: "T") }.to raise_error(Mitmachbox::ForbiddenError) { |error|
        expect(error.api_code).to eq("foreign_project")
      }
    end

    it "exposes the question ids of a comparison_changed error" do
      body = { "code" => "comparison_changed", "details" => { "question_ids" => [3, 4] } }
      allow(Mitmachbox::Client).to receive(:post).and_return(api_response(422, body))

      expect { surveys.start_round(7, title: "T") }.to raise_error(Mitmachbox::ValidationError) { |error|
        expect(error.api_code).to eq("comparison_changed")
        expect(error.details["question_ids"]).to eq([3, 4])
      }
    end
  end

  describe "#discard_round" do
    it "deletes the round path as the acting user and returns nil" do
      allow(Mitmachbox::Client).to receive(:delete).and_return(api_response(204, nil))

      expect(surveys.discard_round(42)).to be_nil

      expect(Mitmachbox::Client).to have_received(:delete) do |url, **options|
        expect(url).to eq("#{base}/surveys/42/round")
        expect(options[:headers]).to eq(acting_headers.merge("Content-Type" => "application/json"))
        expect(options).not_to have_key(:body)
      end
    end

    it "raises a ConflictError for round_not_discardable" do
      body = { "code" => "round_not_discardable", "message" => "has answers" }
      allow(Mitmachbox::Client).to receive(:delete).and_return(api_response(409, body))

      expect { surveys.discard_round(42) }.to raise_error(Mitmachbox::ConflictError) { |error|
        expect(error.api_code).to eq("round_not_discardable")
      }
    end

    it "raises a ForbiddenError for foreign_project" do
      allow(Mitmachbox::Client).to receive(:delete).and_return(api_response(403, { "code" => "foreign_project" }))

      expect { surveys.discard_round(42) }.to raise_error(Mitmachbox::ForbiddenError) { |error|
        expect(error.api_code).to eq("foreign_project")
      }
    end
  end
end

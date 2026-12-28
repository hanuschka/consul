require "rails_helper"

describe Mitmachbox::Error do
  def response_double(code, parsed)
    Struct.new(:code, :parsed_response).new(code, parsed)
  end

  describe ".from_response" do
    it "reads the {code, message, details} envelope" do
      error = described_class.from_response(
        response_double(409, { "code" => "survey_not_started", "message" => "Not started", "details" => { "a" => 1 } })
      )

      expect(error).to be_a(Mitmachbox::ConflictError)
      expect(error.api_code).to eq("survey_not_started")
      expect(error.api_message).to eq("Not started")
      expect(error.details).to eq("a" => 1)
    end

    it "reads the {error, missing} envelope of the publish endpoint" do
      body = { "error" => "translations_incomplete",
               "missing" => [{ "lang" => "en", "kind" => "question", "id" => 3 }] }

      error = described_class.from_response(response_double(422, body))

      expect(error).to be_a(Mitmachbox::ValidationError)
      expect(error.api_code).to eq("translations_incomplete")
      expect(error.details).to eq("missing" => [{ "lang" => "en", "kind" => "question", "id" => 3 }])
    end

    it "prefers code over error when both are present" do
      error = described_class.from_response(response_double(422, { "code" => "invalid_project", "error" => "other" }))

      expect(error.api_code).to eq("invalid_project")
    end

    it "ignores unknown extra keys" do
      error = described_class.from_response(
        response_double(422, { "code" => "project_archived", "message" => "m", "trace_id" => "x", "foo" => [1] })
      )

      expect(error.api_code).to eq("project_archived")
      expect(error.details).to be_nil
    end

    it "does not raise on a non-JSON body" do
      error = described_class.from_response(response_double(502, "<html>Bad Gateway</html>"))

      expect(error).to be_a(Mitmachbox::ApiError)
      expect(error.api_code).to be_nil
      expect(error.details).to be_nil
    end

    it "does not raise when the body cannot be parsed" do
      response = instance_double(HTTParty::Response, code: 500)
      allow(response).to receive(:parsed_response).and_raise(JSON::ParserError)

      expect { described_class.from_response(response) }.not_to raise_error
      expect(described_class.from_response(response).api_code).to be_nil
    end
  end
end

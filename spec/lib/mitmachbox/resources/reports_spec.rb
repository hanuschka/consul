require "rails_helper"

describe Mitmachbox::Resources::Reports do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:reports) { described_class.new(client) }

  describe "#find" do
    it "gets the report of the survey" do
      allow(client).to receive(:get).and_return({ "summary" => {} })

      expect(reports.find(7)).to eq({ "summary" => {} })
      expect(client).to have_received(:get).with("/surveys/7/report")
    end

    it "percent-encodes the survey id" do
      allow(client).to receive(:get).and_return({})

      reports.find("1/../x")

      expect(client).to have_received(:get).with("/surveys/1%2F..%2Fx/report")
    end

    it "refuses a dot segment before any request" do
      allow(client).to receive(:get)

      expect { reports.find("..") }.to raise_error(Mitmachbox::NotFoundError)
      expect(client).not_to have_received(:get)
    end

    it "lets a foreign project's 403 through as ForbiddenError" do
      allow(client).to receive(:get).and_raise(Mitmachbox::ForbiddenError.new("Forbidden", api_code: "foreign_project"))

      expect { reports.find(7) }.to raise_error(Mitmachbox::ForbiddenError)
    end
  end

  describe "#crosstab" do
    it "gets the cross tab of a question by a feature" do
      allow(client).to receive(:get).and_return({ "groups" => [] })

      expect(reports.crosstab(7, question: "q-1", by: "channel")).to eq({ "groups" => [] })
      expect(client).to have_received(:get).with(
        "/surveys/7/report/crosstab",
        query: { question: "q-1", by: "channel" }
      )
    end

    it "percent-encodes the survey id" do
      allow(client).to receive(:get).and_return({})

      reports.crosstab("1/../x", question: "q-1", by: "channel")

      expect(client).to have_received(:get).with(
        "/surveys/1%2F..%2Fx/report/crosstab",
        query: { question: "q-1", by: "channel" }
      )
    end
  end

  describe "#pin_crosstabs" do
    let(:pairs) { [{ question: "q-1", by: "channel" }, { question: "q-2", by: "q-3" }] }

    it "puts the pairs and returns the report" do
      allow(client).to receive(:put).and_return({ "pinned_crosstabs" => pairs })

      expect(reports.pin_crosstabs(7, pairs)).to eq({ "pinned_crosstabs" => pairs })
      expect(client).to have_received(:put).with(
        "/surveys/7/report/pinned-crosstabs",
        body: { pinned_crosstabs: pairs }
      )
    end

    it "sends an empty list to remove every pinned cross tab" do
      allow(client).to receive(:put).and_return({})

      reports.pin_crosstabs(7, [])

      expect(client).to have_received(:put).with(
        "/surveys/7/report/pinned-crosstabs",
        body: { pinned_crosstabs: [] }
      )
    end
  end

  describe "#update_insights" do
    it "puts the key figures with the approve flag and returns the report" do
      allow(client).to receive(:put).and_return({ "insights" => { "approved" => true } })

      result = reports.update_insights(
        7,
        headline: [{ value: "120", label: "Teilnahmen" }, { "value" => "3", "label" => "Orte" }],
        approve: true
      )

      expect(result).to eq({ "insights" => { "approved" => true } })
      expect(client).to have_received(:put).with(
        "/surveys/7/report/insights",
        body: {
          content: { headline: [{ "value" => "120", "label" => "Teilnahmen" }, { "value" => "3", "label" => "Orte" }] },
          approve: true
        }
      )
    end

    it "sends approve false for a draft" do
      allow(client).to receive(:put).and_return({})

      reports.update_insights(7, headline: [], approve: nil)

      expect(client).to have_received(:put).with(
        "/surveys/7/report/insights",
        body: { content: { headline: [] }, approve: false }
      )
    end

    it "percent-encodes the survey id" do
      allow(client).to receive(:put).and_return({})

      reports.update_insights("1/../x", headline: [], approve: false)

      expect(client).to have_received(:put).with("/surveys/1%2F..%2Fx/report/insights", body: anything)
    end
  end
end

require "rails_helper"

describe Mitmachbox::Resources::LoanSummary do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:loan_summary) { described_class.new(client) }

  it "gets the summary of a year" do
    answer = { "year" => 2026, "responses_count" => 12 }
    allow(client).to receive(:get).and_return(answer)

    expect(loan_summary.find(year: 2026)).to eq(answer)
    expect(client).to have_received(:get).with("/loan-summary", query: { year: 2026 })
  end
end

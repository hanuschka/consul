require "rails_helper"

describe Mitmachbox::Resources::AccessCodes do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:access_codes) { described_class.new(client) }
  let(:sheet_path) { "/surveys/7/access-codes/2/codes.pdf" }
  let(:survey_page) { "https://beteiligung.example.de/stadtbuecherei?projekt_phase_id=3" }

  before { allow(client).to receive(:get_raw).and_return("%PDF-") }

  it "asks for a batch's sheet with the survey page to print" do
    expect(access_codes.pdf(7, 2, online_url: survey_page)).to eq("%PDF-")
    expect(client).to have_received(:get_raw).with(sheet_path, query: { online_url: survey_page })
  end

  it "asks for a sheet without an online address when there is no page to name" do
    access_codes.pdf(7, 2)

    expect(client).to have_received(:get_raw).with(sheet_path, query: { online: false })
  end
end

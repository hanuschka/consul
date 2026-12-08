require "rails_helper"

describe ProjektImports::FetchConsulBundleService do
  let(:source_url) { "https://beteiligung.example.org/projekts/radweg" }
  let(:projekt_exports) { double(:projekt_exports) }

  before do
    allow(DtApi::Client).to receive(:new).and_return(double(:dt_client, projekt_exports: projekt_exports))
  end

  def answer(success:, body: nil)
    allow(projekt_exports).to receive(:fetch)
      .and_return(instance_double(DtApi::Response, success?: success, parsed_response: body))
  end

  def fetch(url = source_url)
    described_class.call(source_url: url)
  end

  def error_for(reason, **interpolations)
    I18n.t("adm.projekts.imports.errors.consul_projekt.#{reason}", **interpolations)
  end

  it "asks demokratie.today for the projekt at the address and hands back the bundle" do
    answer(success: true, body: { "export" => { "format_version" => 1, "projekt" => {} } })

    result = fetch("  #{source_url}  ")

    expect(projekt_exports).to have_received(:fetch).with(source_url)
    expect(result).to be_success
    expect(result.data[:bundle]).to eq("format_version" => 1, "projekt" => {})
  end

  it "refuses a blank address without asking anyone" do
    result = fetch(" ")

    expect(result.error).to eq error_for("blank")
    expect(DtApi::Client).not_to have_received(:new)
  end

  ["ftp://beteiligung.example.org/projekts/1", "beteiligung.example.org/projekts/1", "https://"].each do |url|
    it "refuses #{url.inspect} as an address it cannot read" do
      result = fetch(url)

      expect(result.error).to eq error_for("invalid")
      expect(result.error_details).to eq("reason" => "invalid", "source_url" => url)
    end
  end

  it "reports a source it could not reach" do
    answer(success: false)

    expect(fetch.error_details).to eq("reason" => "unreachable", "source_url" => source_url)
  end

  it "reports a failed connection the same way" do
    allow(projekt_exports).to receive(:fetch).and_raise(SocketError)

    expect(fetch.error).to eq error_for("unreachable")
  end

  it "reports an answer without a projekt" do
    answer(success: true, body: { "export" => nil })

    expect(fetch.error).to eq error_for("empty")
  end

  it "refuses a format version this instance cannot read" do
    answer(success: true, body: { "export" => { "format_version" => 2 } })

    result = fetch

    expect(result.error).to eq error_for("unsupported_format", version: "2")
    expect(result.error_details["reason"]).to eq "unsupported_format"
  end

  it "refuses a bundle without a format version" do
    answer(success: true, body: { "export" => { "projekt" => {} } })

    expect(fetch.error).to eq error_for("unsupported_format", version: "?")
  end
end

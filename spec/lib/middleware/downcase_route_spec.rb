require "rails_helper"

describe DowncaseRoute do
  let(:inner_app) { ->(_env) { [200, { "content-type" => "text/plain" }, ["inner"]] } }
  let(:app) { Rack::Lint.new(described_class.new(inner_app)) }

  def call(path, method: "GET", path_info: nil)
    env = Rack::MockRequest.env_for(path, method: method)
    env["PATH_INFO"] = path_info if path_info
    status, headers, body = app.call(env)
    body.close if body.respond_to?(:close)
    [status, headers]
  end

  it "redirects a path with capital letters to its lowercase form" do
    status, headers = call("/Projekts/Mein-Projekt")

    expect(status).to eq 301
    expect(headers["location"]).to eq "/projekts/mein-projekt"
    expect(headers["cache-control"]).to eq "max-age=3600"
  end

  it "keeps the query string as it is" do
    _status, headers = call("/Projekts?Filter=Aktiv")

    expect(headers["location"]).to eq "/projekts?Filter=Aktiv"
  end

  it "redirects a HEAD request" do
    status, _headers = call("/Projekts", method: "HEAD")

    expect(status).to eq 301
  end

  it "collapses leading slashes so the target stays on this host" do
    _status, headers = call("/", path_info: "//Example.org/Pfad")

    expect(headers["location"]).to eq "/example.org/pfad"
  end

  it "passes a lowercase path through" do
    status, _headers = call("/projekts")

    expect(status).to eq 200
  end

  it "passes a POST with capital letters through" do
    status, _headers = call("/Projekts", method: "POST")

    expect(status).to eq 200
  end

  it "passes paths under the skipped prefixes through" do
    %w[/rails/active_storage/blobs/Abc/Bild.PNG /assets/Logo.svg /admin/Settings].each do |path|
      status, _headers = call(path)

      expect(status).to eq(200), "expected #{path} to pass through"
    end
  end
end

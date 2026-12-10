require "rails_helper"

describe Mitmachbox::Resources::Base do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:access_codes) { Mitmachbox::Resources::AccessCodes.new(client) }

  it "percent-encodes a path segment" do
    allow(client).to receive(:delete)

    access_codes.destroy(7, "a/b?c")

    expect(client).to have_received(:delete).with("/surveys/7/access-codes/a%2Fb%3Fc")
  end

  %w[. ..].each do |dots|
    it "refuses the dot segment #{dots.inspect} as not found, without a request" do
      allow(client).to receive(:delete)
      allow(client).to receive(:get_raw)

      expect { access_codes.destroy(7, dots) }.to raise_error(Mitmachbox::NotFoundError)
      expect { access_codes.pdf(dots, 1) }.to raise_error(Mitmachbox::NotFoundError)
      expect(client).not_to have_received(:delete)
      expect(client).not_to have_received(:get_raw)
    end
  end
end

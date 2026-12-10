require "rails_helper"

describe Mitmachbox::Resources::ProjectResults do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:results) { described_class.new(client) }

  describe "#find" do
    it "gets the results of the project" do
      allow(client).to receive(:get).and_return({ "available" => true })

      expect(results.find(7)).to eq({ "available" => true })
      expect(client).to have_received(:get).with("/projects/7/results")
    end

    it "percent-encodes the id" do
      allow(client).to receive(:get).and_return({})

      results.find("a/b")

      expect(client).to have_received(:get).with("/projects/a%2Fb/results")
    end

    it "refuses a dot segment before any request" do
      allow(client).to receive(:get)

      expect { results.find("..") }.to raise_error(Mitmachbox::NotFoundError)
      expect(client).not_to have_received(:get)
    end
  end

  describe "#update_sources" do
    it "puts the survey ids" do
      allow(client).to receive(:put).and_return({ "sources" => [1, 2] })

      expect(results.update_sources(7, [1, 2])).to eq({ "sources" => [1, 2] })
      expect(client).to have_received(:put).with("/projects/7/results/sources", body: { survey_ids: [1, 2] })
    end

    it "sends an empty list" do
      allow(client).to receive(:put).and_return({})

      results.update_sources(7, [])

      expect(client).to have_received(:put).with("/projects/7/results/sources", body: { survey_ids: [] })
    end
  end

  describe "#result_tafel" do
    it "gets the result board" do
      allow(client).to receive(:get).and_return({ "content" => {} })

      expect(results.result_tafel(7)).to eq({ "content" => {} })
      expect(client).to have_received(:get).with("/projects/7/results/result-tafel")
    end
  end

  describe "#update_result_tafel" do
    it "puts the content" do
      content = { "headline" => "Danke", "kennzahlen" => [{ "value" => "120", "label" => "Teilnahmen" }] }
      allow(client).to receive(:put).and_return({ "content" => content })

      expect(results.update_result_tafel(7, content: content)).to eq({ "content" => content })
      expect(client).to have_received(:put).with("/projects/7/results/result-tafel", body: { content: content })
    end
  end

  describe "#social_graphics" do
    it "gets the list of graphics" do
      allow(client).to receive(:get).and_return({ "graphics" => [] })

      expect(results.social_graphics(7)).to eq({ "graphics" => [] })
      expect(client).to have_received(:get).with("/projects/7/results/social-graphics")
    end
  end

  describe "downloads" do
    before { allow(client).to receive(:get_raw).and_return("BYTES") }

    {
      result_tafel_pdf: "result-tafel.pdf",
      result_foil_pdf: "ergebnis-folie.pdf",
      result_tafel_png: "result-tafel.png"
    }.each do |method_name, file|
      it "#{method_name} returns the raw bytes of #{file}, waiting up to 90 seconds" do
        expect(results.public_send(method_name, 7)).to eq("BYTES")
        expect(client).to have_received(:get_raw).with("/projects/7/results/#{file}", read_timeout: 90)
      end
    end

    it "social_graphic_png sends no query without a backdrop" do
      expect(results.social_graphic_png(7, "press")).to eq("BYTES")
      expect(client).to have_received(:get_raw).with("/projects/7/results/social-graphics/press.png", read_timeout: 90)
    end

    it "social_graphic_png sends the backdrop as query" do
      results.social_graphic_png(7, "press", backdrop: "park")

      expect(client).to have_received(:get_raw).with(
        "/projects/7/results/social-graphics/press.png", query: { backdrop: "park" }, read_timeout: 90
      )
    end

    it "social_graphic_png treats a blank backdrop as none" do
      results.social_graphic_png(7, "press", backdrop: "")

      expect(client).to have_received(:get_raw).with("/projects/7/results/social-graphics/press.png", read_timeout: 90)
    end

    it "percent-encodes the variant and refuses a dot segment" do
      results.social_graphic_png(7, "a/b")

      expect(client).to have_received(:get_raw).with("/projects/7/results/social-graphics/a%2Fb.png", read_timeout: 90)
      expect { results.social_graphic_png(7, "..") }.to raise_error(Mitmachbox::NotFoundError)
    end
  end
end

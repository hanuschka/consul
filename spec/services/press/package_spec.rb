require "rails_helper"
require "mitmachbox/error"

describe Press::Package do
  let(:projekt) { create(:projekt) }
  let(:texts) { {} }
  let(:selected) { [] }
  let(:values) do
    { "headline" => "Das haben Sie gesagt", "dank" => "Danke!",
      "kennzahlen" => [{ "value" => "57", "label" => "Vorschläge" }],
      "naechste_schritte" => "Der Rat entscheidet im Januar." }
  end
  let(:content) do
    instance_double(Press::Content, saved?: true, values: values, participants_total: 12, participations?: false,
                                    period: [Date.new(2026, 10, 12), Date.new(2026, 11, 2)],
                                    selected_phases: selected).tap do |double|
      allow(double).to receive(:text) { |kind| texts[kind] }
    end
  end
  let(:graphics) { Press::Graphics.new(projekt, content: content) }
  let(:package) { described_class.new(projekt, content: content, graphics: graphics) }
  let(:png_calls) { [] }

  before do
    projekt.page.update!(title: "Neue Bibliothek", slug: "neue-bibliothek")
    set_setting("org_name", "Stadt Beispiel")
    allow(Mitmachbox).to receive(:configured?).and_return(false)
    calls = png_calls
    allow(graphics).to receive(:png) do |variant|
      calls << variant
      "\x89PNG-#{variant}".b
    end
  end

  def entries(result)
    names = {}
    Zip::InputStream.open(StringIO.new(result.data)) do |zip|
      while (entry = zip.get_next_entry)
        names[entry.name] = zip.read
      end
    end
    names
  end

  def methods_of(result)
    methods = {}
    Zip::File.open_buffer(StringIO.new(result.data)) do |zip|
      zip.each { |entry| methods[entry.name] = entry.compression_method }
    end
    methods
  end

  def renderer_down(timeout: false)
    Press::Graphics::RendererUnavailable.new("Chrome is down", timeout: timeout)
  end

  describe "Result" do
    it "carries the data, the filename and the missing parts" do
      expect(described_class::Result.members).to eq %i[data filename missing]
    end
  end

  describe "#social" do
    it "zips the four squares under their filenames" do
      travel_to(Time.zone.local(2026, 11, 30, 10)) do
        result = package.social

        expect(result.filename).to eq "social-media-neue-bibliothek-2026-11-30.zip"
        expect(result.missing).to eq []
        expect(entries(result).keys).to match_array(Press::Graphics::SOCIAL.map { |variant| graphics.filename(variant) })
        expect(entries(result)[graphics.filename("kennzahl")]).to eq "\x89PNG-kennzahl".b
      end
    end

    it "offers only the available variants" do
      values["kennzahlen"] = []
      values["naechste_schritte"] = ""

      result = package.social

      expect(entries(result).keys).to eq [graphics.filename("teilnahme")]
      expect(png_calls).to eq %w[teilnahme]
      expect(result.missing).to eq []
    end

    it "stores the PNGs uncompressed" do
      expect(methods_of(package.social).values.uniq).to eq [Zip::Entry::STORED]
    end

    it "leaves out a variant the renderer cannot draw, names it and adds fehlt.txt" do
      allow(graphics).to receive(:png) do |variant|
        raise renderer_down if variant == "kennzahl"

        "\x89PNG".b
      end

      result = package.social
      files = entries(result)

      expect(result.missing).to eq ["Kennzahl"]
      expect(files.keys).not_to include(graphics.filename("kennzahl"))
      expect(files.keys.size).to eq 4
      expect(files["fehlt.txt"]).to eq "Nicht im Paket: Kennzahl.\n"
      expect(methods_of(result)["fehlt.txt"]).to eq Zip::Entry::DEFLATED
    end

    it "counts an overflow like a missing renderer and names the part" do
      allow(graphics).to receive(:png) do |variant|
        raise Press::Graphics::Overflow, %w[headline] if variant == "ergebnis"

        "\x89PNG".b
      end

      result = package.social

      expect(result.missing).to eq ["Ergebnis"]
      expect(entries(result).keys).not_to include(graphics.filename("ergebnis"))
      expect(entries(result)["fehlt.txt"].force_encoding("UTF-8")).to eq(
        "Nicht im Paket: Ergebnis.\nErgebnis: Ein Text ist für die Grafik zu lang: Überschrift. Bitte kürzen.\n"
      )
    end

    it "stores a large PNG intact (central directory and CRC)" do
      big = "\x89PNG".b + Random.new(1).bytes(600_000)
      allow(graphics).to receive(:png).and_return(big)

      result = package.social
      read = {}
      Zip::File.open_buffer(StringIO.new(result.data)) do |zip|
        zip.each { |entry| read[entry.name] = entry.get_input_stream.read }
      end

      expect(read.size).to eq 4
      expect(read.values.uniq).to eq [big]
    end

    it "gives no data when nothing is available" do
      values["kennzahlen"] = []
      values["naechste_schritte"] = ""
      allow(content).to receive(:participants_total).and_return(0)

      result = package.social

      expect(result.data).to be_nil
      expect(result.missing).to eq []
      expect(png_calls).to be_empty
    end

    it "gives no data and names every part when all renders fail" do
      allow(graphics).to receive(:png).and_raise(renderer_down)

      result = package.social

      expect(result.data).to be_nil
      expect(result.missing).to eq ["Ergebnis", "Kennzahl", "Teilnahme", "So geht es weiter"]
    end

    it "stops rendering after a timeout and names the rest as missing" do
      attempts = []
      allow(graphics).to receive(:png) do |variant|
        attempts << variant
        raise renderer_down(timeout: true)
      end

      result = package.social

      expect(attempts).to eq %w[ergebnis]
      expect(result.data).to be_nil
      expect(result.missing).to eq ["Ergebnis", "Kennzahl", "Teilnahme", "So geht es weiter"]
    end

    it "keeps rendering after a failure that is not a timeout" do
      attempts = []
      allow(graphics).to receive(:png) do |variant|
        attempts << variant
        raise renderer_down if variant == "ergebnis"

        "\x89PNG".b
      end

      result = package.social

      expect(attempts).to eq %w[ergebnis kennzahl teilnahme weiter]
      expect(result.missing).to eq ["Ergebnis"]
    end
  end

  describe "#press" do
    let(:texts) do
      { "press_release" => "Die Beteiligung war ein Erfolg.\n\nDanke an alle.",
        "amtsblatt" => "Amtlicher Text." }
    end

    it "zips the texts, both infographics and the caption in order" do
      result = travel_to(Time.zone.local(2026, 11, 30, 10)) { package.press }
      files = entries(result)

      expect(result.filename).to eq "pressepaket-neue-bibliothek-2026-11-30.zip"
      expect(result.missing).to eq []
      expect(files.keys).to eq %w[pressemitteilung.docx amtsblatt.docx infografik.png infografik-graustufen.png
                                  bildunterschrift.txt]
      expect(files["infografik.png"]).to eq "\x89PNG-infografik".b
      expect(files["infografik-graustufen.png"]).to eq "\x89PNG-infografik_grau".b
    end

    it "writes the caption and the credit" do
      files = entries(package.press)

      expect(files["bildunterschrift.txt"].force_encoding("UTF-8"))
        .to eq "Ergebnisse der Beteiligung „Neue Bibliothek“ (Grafik).\n\nGrafik: Stadt Beispiel\n"
    end

    it "leaves the credit out without an instance name" do
      set_setting("org_name", "")

      expect(entries(package.press)["bildunterschrift.txt"].force_encoding("UTF-8"))
        .to eq "Ergebnisse der Beteiligung „Neue Bibliothek“ (Grafik).\n"
    end

    it "builds the DOCX files with Press::Docx" do
      allow(Press::Docx).to receive(:call).and_call_original

      files = entries(package.press)

      expect(Press::Docx).to have_received(:call).with(kind: "press_release", projekt: projekt, text: texts["press_release"])
      expect(Press::Docx).to have_received(:call).with(kind: "amtsblatt", projekt: projekt, text: texts["amtsblatt"])
      expect(files["pressemitteilung.docx"]).to start_with("PK")
    end

    it "includes only the texts that exist" do
      texts.delete("amtsblatt")
      texts["press_release"] = "   "

      expect(entries(package.press).keys).to eq %w[infografik.png infografik-graustufen.png bildunterschrift.txt]
    end

    it "stores PNG and DOCX uncompressed and the text files deflated" do
      methods = methods_of(package.press)

      expect(methods["pressemitteilung.docx"]).to eq Zip::Entry::STORED
      expect(methods["infografik.png"]).to eq Zip::Entry::STORED
      expect(methods["bildunterschrift.txt"]).to eq Zip::Entry::DEFLATED
    end

    it "leaves out an infographic without figures without calling it missing" do
      values["kennzahlen"] = []

      result = package.press

      expect(entries(result).keys).to eq %w[pressemitteilung.docx amtsblatt.docx bildunterschrift.txt]
      expect(result.missing).to eq []
    end

    it "names a failed infographic and adds fehlt.txt" do
      allow(graphics).to receive(:png) do |variant|
        raise Press::Graphics::Overflow, %w[kennzahlen] if variant == "infografik_grau"

        "\x89PNG".b
      end

      result = package.press

      expect(result.missing).to eq ["Infografik in Graustufen"]
      expect(entries(result)["fehlt.txt"].force_encoding("UTF-8")).to eq(
        "Nicht im Paket: Infografik in Graustufen.\n" \
        "Infografik in Graustufen: Ein Text ist für die Grafik zu lang: Kennzahlen. Bitte kürzen.\n"
      )
    end

    it "stops rendering after a timeout" do
      attempts = []
      allow(graphics).to receive(:png) do |variant|
        attempts << variant
        raise renderer_down(timeout: true)
      end

      result = package.press

      expect(attempts).to eq %w[infografik]
      expect(result.missing).to eq ["Infografik", "Infografik in Graustufen"]
      expect(entries(result).keys).to eq %w[pressemitteilung.docx amtsblatt.docx bildunterschrift.txt fehlt.txt]
    end

    it "gives no data when there is nothing to put in" do
      texts.clear
      values["kennzahlen"] = []

      result = package.press

      expect(result.data).to be_nil
      expect(result.missing).to eq []
    end

    it "still gives a package of texts when the infographics cannot be drawn" do
      allow(graphics).to receive(:png).and_raise(renderer_down)

      result = package.press

      expect(entries(result).keys).to eq %w[pressemitteilung.docx amtsblatt.docx bildunterschrift.txt fehlt.txt]
      expect(entries(result)["fehlt.txt"].force_encoding("UTF-8")).to eq "Nicht im Paket: Infografik, Infografik in Graustufen.\n"
    end

    describe "the press photo" do
      let(:phase) { create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: "7") }
      let(:selected) { [phase] }
      let(:surveys) { instance_double(Mitmachbox::Resources::Surveys, find: { "project" => { "id" => "proj-1" } }) }
      let(:project_results) { instance_double(Mitmachbox::Resources::ProjectResults, social_graphic_png: "\x89PNG-photo".b) }
      let(:client) { instance_double(Mitmachbox::Client, surveys: surveys, project_results: project_results) }
      let(:user) { create(:user) }
      let(:package) { described_class.new(projekt, content: content, graphics: graphics, acting_user: user) }

      before do
        allow(Mitmachbox).to receive(:configured?).and_return(true)
        allow(Mitmachbox::Client).to receive(:new).and_return(client)
      end

      it "adds pressefoto.png from the platform project, without a backdrop" do
        result = package.press

        expect(surveys).to have_received(:find).with("7")
        expect(project_results).to have_received(:social_graphic_png).with("proj-1", "pressefoto", backdrop: nil)
        expect(Mitmachbox::Client).to have_received(:new).with(acting_user: user)
        expect(entries(result).keys).to eq %w[pressemitteilung.docx amtsblatt.docx infografik.png
                                              infografik-graustufen.png pressefoto.png bildunterschrift.txt]
        expect(entries(result)["pressefoto.png"]).to eq "\x89PNG-photo".b
        expect(methods_of(result)["pressefoto.png"]).to eq Zip::Entry::STORED
        expect(result.missing).to eq []
      end

      it "skips the platform and names the Pressefoto when the local renders used the time budget" do
        stub_const("Press::Package::PHOTO_BUDGET", 0)

        result = package.press

        expect(Mitmachbox::Client).not_to have_received(:new)
        expect(result.missing).to eq ["Pressefoto"]
        expect(entries(result)["fehlt.txt"]).to eq "Nicht im Paket: Pressefoto.\n"
        expect(entries(result).keys).to include("infografik.png")
      end

      it "asks only the first platform project, even when it does not deliver" do
        selected << create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: "8")
        allow(surveys).to receive(:find).with("7").and_return({ "project" => { "id" => "proj-1" } })
        allow(surveys).to receive(:find).with("8").and_return({ "project" => { "id" => "proj-2" } })
        allow(project_results).to receive(:social_graphic_png).and_raise(Mitmachbox::ApiError)

        result = package.press

        expect(project_results).to have_received(:social_graphic_png).once
        expect(surveys).not_to have_received(:find).with("8")
        expect(result.missing).to eq ["Pressefoto"]
      end

      it "names the Pressefoto when the platform fails" do
        allow(project_results).to receive(:social_graphic_png).and_raise(Mitmachbox::ApiError)

        result = package.press

        expect(result.missing).to eq ["Pressefoto"]
        expect(entries(result).keys).not_to include("pressefoto.png")
        expect(entries(result)["fehlt.txt"]).to eq "Nicht im Paket: Pressefoto.\n"
      end

      it "names the Pressefoto when the platform is unreachable and asks only once" do
        second = create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: "8")
        selected << second
        allow(surveys).to receive(:find).and_raise(Mitmachbox::ConnectionError)

        result = package.press

        expect(result.missing).to eq ["Pressefoto"]
        expect(surveys).to have_received(:find).once
      end

      # M6: a 200 with a JSON content type and a broken body raises JSON::ParserError
      it "names the Pressefoto and moves on when the survey answer is no JSON" do
        second = create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: "8")
        selected << second
        allow(surveys).to receive(:find).with("7").and_raise(JSON::ParserError, "unexpected token")
        allow(surveys).to receive(:find).with("8").and_return({ "project" => { "id" => "proj-2" } })

        result = package.press

        expect(project_results).to have_received(:social_graphic_png).with("proj-2", "pressefoto", backdrop: nil)
        expect(entries(result).keys).to include("pressefoto.png", "infografik.png")
      end

      it "names the Pressefoto when the photo answer is no JSON" do
        allow(project_results).to receive(:social_graphic_png).and_raise(JSON::ParserError, "unexpected token")

        result = package.press

        expect(result.missing).to eq ["Pressefoto"]
        expect(entries(result).keys).to include("infografik.png")
      end

      it "tries the next phase after a refusal" do
        second = create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: "8")
        selected << second
        allow(surveys).to receive(:find).with("7").and_raise(Mitmachbox::NotFoundError)
        allow(surveys).to receive(:find).with("8").and_return({ "project" => { "id" => "proj-2" } })

        result = package.press

        expect(project_results).to have_received(:social_graphic_png).with("proj-2", "pressefoto", backdrop: nil)
        expect(result.missing).to eq []
        expect(entries(result).keys).to include("pressefoto.png")
      end

      it "asks the platform once for phases of the same project" do
        selected << create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: "8")
        allow(surveys).to receive(:find).and_return({ "project" => { "id" => "proj-1" } })

        package.press

        expect(project_results).to have_received(:social_graphic_png).once
      end

      it "leaves the photo out silently when the survey has no platform project" do
        allow(surveys).to receive(:find).and_return({ "project" => nil })

        result = package.press

        expect(project_results).not_to have_received(:social_graphic_png)
        expect(result.missing).to eq []
        expect(entries(result).keys).not_to include("pressefoto.png")
      end

      it "ignores a Mitmachbox phase without a created survey and other phase types" do
        phase.update_column(:mitmachbox_survey_id, nil)
        selected << create(:proposal_phase, projekt: projekt)

        result = package.press

        expect(Mitmachbox::Client).not_to have_received(:new)
        expect(result.missing).to eq []
      end

      it "does not ask the platform when it is not configured" do
        allow(Mitmachbox).to receive(:configured?).and_return(false)

        result = package.press

        expect(Mitmachbox::Client).not_to have_received(:new)
        expect(result.missing).to eq []
      end

      it "names the Pressefoto for an empty answer" do
        allow(project_results).to receive(:social_graphic_png).and_return("")

        expect(package.press.missing).to eq ["Pressefoto"]
      end

      it "does not stop the photo after a renderer timeout" do
        allow(graphics).to receive(:png).and_raise(renderer_down(timeout: true))

        result = package.press

        expect(result.missing).to eq ["Infografik", "Infografik in Graustufen"]
        expect(entries(result).keys).to include("pressefoto.png")
      end
    end
  end
end

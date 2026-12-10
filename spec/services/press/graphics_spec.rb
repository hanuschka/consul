require "rails_helper"

describe Press::Graphics do
  let(:projekt) { create(:projekt) }
  let(:saved) { true }
  let(:participants) { 1234 }
  let(:participations) { false }
  let(:period) { [Date.new(2026, 10, 12), Date.new(2026, 11, 2)] }
  let(:values) do
    { "headline" => "Das haben Sie gesagt", "dank" => "Danke an alle!",
      "kennzahlen" => [{ "value" => "57", "label" => "Vorschläge" }, { "value" => "12", "label" => "Kommentare" }],
      "naechste_schritte" => "Der Rat entscheidet im Januar." }
  end
  let(:content) do
    instance_double(Press::Content, saved?: saved, values: values, participants_total: participants,
                                    participations?: participations, period: period)
  end
  let(:graphics) { described_class.new(projekt, content: content) }
  let(:grover_calls) { [] }
  let(:png_bytes) { "\x89PNG\r\n\x1A\nfake".b }

  before do
    projekt.page.update!(title: "Neue Bibliothek", slug: "neue-bibliothek")
    calls = grover_calls
    bytes = png_bytes
    allow(Grover).to receive(:new) do |html, **options|
      calls << { html: html, options: options }
      instance_double(Grover, to_png: bytes)
    end
  end

  def doc(variant)
    Nokogiri::HTML(graphics.html(variant))
  end

  def sizes(node)
    [node["data-fit-max"], node["data-fit-min"]]
  end

  def stub_grover_error(error)
    allow(Grover).to receive(:new).and_return(instance_double(Grover).tap { |grover|
      allow(grover).to receive(:to_png).and_raise(error)
    })
  end

  describe "constants" do
    it "lists the six variants with their size and scale" do
      expect(described_class::VARIANTS).to eq(
        "ergebnis" => [1080, 1080, 1], "kennzahl" => [1080, 1080, 1], "teilnahme" => [1080, 1080, 1],
        "weiter" => [1080, 1080, 1], "infografik" => [1920, 1080, 2], "infografik_grau" => [1920, 1080, 2]
      )
      expect(described_class::SOCIAL).to eq %w[ergebnis kennzahl teilnahme weiter]
      expect(described_class::PRESS).to eq %w[infografik infografik_grau]
    end
  end

  describe "#entry" do
    it "offers every variant with saved figures, participants and next steps" do
      described_class::VARIANTS.each_key do |variant|
        expect(graphics.entry(variant)).to eq("variant" => variant, "available" => true, "reason" => nil)
      end
    end

    it "refuses the figure graphics without a saved figure" do
      values["kennzahlen"] = [{ "value" => "", "label" => "Ohne Zahl" }]

      %w[ergebnis kennzahl infografik infografik_grau].each do |variant|
        expect(graphics.entry(variant)).to include("available" => false, "reason" => "no_figures")
      end
      expect(graphics.entry("teilnahme")["available"]).to be true
    end

    it "shows nothing from the evaluation's suggestion while nothing is saved" do
      allow(content).to receive(:saved?).and_return(false)

      %w[ergebnis kennzahl infografik infografik_grau].each do |variant|
        expect(graphics.entry(variant)["reason"]).to eq "no_figures"
      end
      expect(graphics.entry("weiter")["reason"]).to eq "no_next_steps"
      expect(graphics.entry("teilnahme")["available"]).to be true
    end

    it "refuses teilnahme without participants" do
      allow(content).to receive(:participants_total).and_return(0)

      expect(graphics.entry("teilnahme")).to include("available" => false, "reason" => "no_participants")
    end

    it "refuses weiter while „So geht es weiter“ is blank" do
      values["naechste_schritte"] = "   "

      expect(graphics.entry("weiter")).to include("available" => false, "reason" => "no_next_steps")
    end

    it "raises for an unknown variant" do
      expect { graphics.entry("tafel") }.to raise_error(ArgumentError)
    end
  end

  describe "#png" do
    it "screenshots the page at the variant's viewport and scale, waiting for the fitted text" do
      expect(graphics.png("ergebnis")).to eq png_bytes

      options = grover_calls.last[:options]
      expect(options[:viewport]).to eq(width: 1080, height: 1080, device_scale_factor: 1)
      expect(options[:wait_for_selector]).to eq "html[data-ready='true']"
      expect(options[:full_page]).to be false
      expect(options[:raise_on_js_error]).to be true
      expect(options[:execute_script]).to include("dataset.overflow")
    end

    it "screenshots the infographic at twice its CSS size" do
      graphics.png("infografik_grau")

      expect(grover_calls.last[:options][:viewport]).to eq(width: 1920, height: 1080, device_scale_factor: 2)
    end

    it "hands Puppeteer the scale and every timeout under the names it reads" do
      allow(Grover).to receive(:new).and_call_original
      options = Grover.new("<p></p>", **graphics.send(:grover_options, "infografik")).send(:normalized_options, path: nil)

      expect(options["viewport"]).to include("width" => 1920, "height" => 1080, "deviceScaleFactor" => 2)
      expect(options).to include("timeout" => 20_000, "launchTimeout" => 20_000, "convertTimeout" => 20_000)
      expect(options["waitForSelectorOptions"]).to eq("timeout" => 20_000)
    end

    it "gives the overflow check a deadline and fails it on an error in the fitting" do
      script = graphics.send(:grover_options, "ergebnis")[:execute_script]

      expect(script).to start_with("Promise.race([")
      expect(script).to include("press-timeout")
      expect(script).to include("setTimeout(() => reject(new Error(\"press-timeout\")), 15000)")
      expect(script).to include("root.dataset.error")
    end

    it "renders a self-contained page whose fitting script always marks it ready" do
      graphics.png("ergebnis")
      html = grover_calls.last[:html]

      expect(html).to include("data-fit-max")
      expect(html).to match(/finally \{\s*root\.dataset\.ready = "true";/)
      expect(html).to include("root.dataset.error =")
      expect(html).to include("setTimeout(fitAll, 8000)")
      expect(html).not_to match(/(src|href)\s*=\s*["']?(https?:)?\/\//i)
      expect(html).not_to match(/url\(\s*["']?(https?:)?\/\//i)
      expect(html).not_to match(/<link\b|<script[^>]+src=|@import/i)
    end

    it "stops a renderer that outlives the deadline and raises RendererUnavailable" do
      stub_const("#{described_class}::RENDER_DEADLINE", 0.2)
      stub_const("#{described_class}::STOP_GRACE", 0.1)
      hanging = Class.new { def to_png = sleep(5) }.new
      allow(Grover).to receive(:new).and_return(hanging)

      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      expect { graphics.png("ergebnis") }.to raise_error(described_class::RendererUnavailable, /Timeout::Error/)
      expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 2
    end

    it "sends TERM to the Node worker of a renderer that outlives the deadline" do
      wait_thr = double(alive?: true, pid: 4242)
      grover = Grover.allocate
      grover.instance_variable_set(:@processor, Grover::Processor.allocate.tap { |processor|
        processor.instance_variable_set(:@wait_thr, wait_thr)
      })
      allow(Process).to receive(:kill)

      graphics.send(:stop_renderer, grover)

      expect(Process).to have_received(:kill).with("TERM", 4242)
    end

    it "raises Overflow with the fields the page reports" do
      stub_grover_error(Grover::JavaScript::Error.new("press-overflow:headline\ndone (pptr:evaluate;...)"))

      expect { graphics.png("ergebnis") }.to raise_error(described_class::Overflow) { |error|
        expect(error.fields).to eq ["headline"]
      }
    end

    it "names several overflowing fields once each" do
      stub_grover_error(Grover::JavaScript::Error.new("press-overflow:kennzahlen,headline"))

      expect { graphics.png("infografik") }.to raise_error(described_class::Overflow) { |error|
        expect(error.fields).to eq %w[kennzahlen headline]
      }
    end

    it "raises RendererUnavailable for a JavaScript error" do
      stub_grover_error(Grover::JavaScript::Error.new("Something broke"))

      expect { graphics.png("ergebnis") }.to raise_error(described_class::RendererUnavailable)
    end

    it "raises RendererUnavailable when Chrome is missing" do
      stub_grover_error(Grover::JavaScript::Error.new("Could not find Chrome (ver. 156.0.8078.47)."))

      expect { graphics.png("ergebnis") }.to raise_error(described_class::RendererUnavailable)
    end

    it "raises RendererUnavailable on a timeout" do
      stub_grover_error(Grover::JavaScript::TimeoutError.new("Waiting for selector failed"))

      expect { graphics.png("kennzahl") }.to raise_error(described_class::RendererUnavailable)
    end

    it "flags the page deadline, the Puppeteer timeout and the render deadline as timeouts" do
      [Grover::JavaScript::Error.new("press-timeout"), Grover::JavaScript::TimeoutError.new("Waiting failed"),
       Timeout::Error.new("execution expired")].each do |error|
        stub_grover_error(error)

        expect { graphics.png("ergebnis") }.to raise_error(described_class::RendererUnavailable) { |raised|
          expect(raised).to be_timeout, error.class.name
        }
      end
    end

    it "does not flag Chrome missing or a fitting error as a timeout" do
      [Grover::JavaScript::Error.new("Could not find Chrome (ver. 156.0.8078.47)."),
       Grover::JavaScript::Error.new("press-render-error: boom"), Errno::ENOENT.new("node")].each do |error|
        stub_grover_error(error)

        expect { graphics.png("ergebnis") }.to raise_error(described_class::RendererUnavailable) { |raised|
          expect(raised).not_to be_timeout, error.class.name
        }
      end
    end

    it "maps a failing page (template or look) to RendererUnavailable without starting Chrome" do
      allow(graphics).to receive(:html).and_raise(ArgumentError, "broken look")

      expect { graphics.png("ergebnis") }.to raise_error(described_class::RendererUnavailable, /broken look/)
      expect(Grover).not_to have_received(:new)

      allow(graphics).to receive(:html).and_call_original
      allow_any_instance_of(Press::Look).to receive(:to_h).and_raise(Errno::ENOENT, "logo")

      expect { graphics.png("ergebnis") }.to raise_error(described_class::RendererUnavailable)
    end

    it "raises RendererUnavailable when the worker or Node is missing" do
      stub_grover_error(Grover::Error.new("Worker process failed"))
      expect { graphics.png("kennzahl") }.to raise_error(described_class::RendererUnavailable)

      stub_grover_error(Errno::ENOENT.new("node"))
      expect { graphics.png("kennzahl") }.to raise_error(described_class::RendererUnavailable)
    end

    it "raises RendererUnavailable for a garbled worker answer and any failing process call" do
      [JSON::ParserError.new("unexpected token at 'npm warn'"), JSON::GeneratorError.new("source sequence is illegal"),
       Errno::EMFILE.new, Errno::ENOMEM.new, Errno::EAGAIN.new, Timeout::Error.new("execution expired")].each do |error|
        stub_grover_error(error)

        expect { graphics.png("kennzahl") }.to raise_error(described_class::RendererUnavailable), error.class.name
      end
    end

    it "raises RendererUnavailable when the fitting script fails or the page misses its deadline" do
      stub_grover_error(Grover::JavaScript::Error.new("press-render-error: boom"))
      expect { graphics.png("ergebnis") }.to raise_error(described_class::RendererUnavailable)

      stub_grover_error(Grover::JavaScript::Error.new("press-timeout"))
      expect { graphics.png("ergebnis") }.to raise_error(described_class::RendererUnavailable)
    end

    it "raises RendererUnavailable for an answer that is no PNG" do
      allow(Grover).to receive(:new).and_return(instance_double(Grover, to_png: nil))

      expect { graphics.png("kennzahl") }.to raise_error(described_class::RendererUnavailable)
    end

    it "refuses an unavailable variant without starting Chrome" do
      values["naechste_schritte"] = ""

      expect { graphics.png("weiter") }.to raise_error(described_class::Unavailable) { |error|
        expect(error.reason).to eq "no_next_steps"
      }
      expect(Grover).not_to have_received(:new)
    end
  end

  describe "#html" do
    it "escapes the project title and every text" do
      allow(graphics).to receive(:title).and_return("<script>alert(1)</script>")
      values["headline"] = "<b>Fett</b>"

      html = graphics.html("ergebnis")

      expect(html).not_to include("<script>alert(1)</script>")
      expect(html).not_to include("<b>Fett</b>")
      expect(html).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
      expect(html).to include("&lt;b&gt;Fett&lt;/b&gt;")
    end

    it "puts the project title on the band and the colour on the root" do
      projekt.update!(color: "#004a83")
      root = doc("ergebnis").at_css("[data-variant='ergebnis']")

      expect(root.at_css(".pg-title").text.strip).to eq "Neue Bibliothek"
      expect(root["style"]).to include("--pg-primary: #004a83")
    end

    it "sets the instance's name, escaped, at the foot and leaves it out when blank" do
      set_setting("org_name", "Stadt <i>Beispiel</i>")

      described_class::VARIANTS.each_key do |variant|
        expect(doc(variant).at_css(".pg-org").text.strip).to eq "Stadt <i>Beispiel</i>"
      end
      expect(graphics.html("ergebnis")).not_to include("<i>Beispiel</i>")

      set_setting("org_name", " ")
      expect(doc("ergebnis").at_css(".pg-org")).to be_nil
    end

    it "greys the root of the greyscale infographic only" do
      expect(doc("infografik_grau").at_css("[data-variant='infografik_grau']")["style"]).to include("filter: grayscale(1)")
      expect(doc("infografik").at_css("[data-variant='infografik']")["style"]).not_to include("grayscale")
    end

    it "sets the platform's start and minimum sizes" do
      ergebnis = doc("ergebnis")
      expect(sizes(ergebnis.at_css("[data-fit='headline']"))).to eq %w[116 72]
      expect(sizes(ergebnis.at_css("[data-fit='dank']"))).to eq %w[40 28]
      expect(ergebnis.css(".pg-value").map { |node| node["data-fit-max"] }).to eq %w[104 104]
      expect(ergebnis.css(".pg-label").map { |node| sizes(node) })
        .to eq [%w[32 22], %w[32 22]]

      values["kennzahlen"] = values["kennzahlen"].first(1)
      expect(doc("ergebnis").at_css(".pg-value")["data-fit-max"]).to eq "140"

      kennzahl = doc("kennzahl")
      expect(sizes(kennzahl.at_css(".pg-k-value"))).to eq %w[340 120]
      expect(kennzahl.at_css(".pg-k-label")["data-fit-max"]).to eq "52"

      expect(sizes(doc("teilnahme").at_css(".pg-p-number"))).to eq %w[320 120]
      expect(sizes(doc("weiter").at_css("[data-fit='naechste_schritte']")))
        .to eq %w[68 30]
      expect(sizes(doc("infografik").at_css("[data-fit='headline']")))
        .to eq %w[104 64]
    end

    it "sizes the infographic's figures by their number" do
      expect(doc("infografik").css(".pg-value").map { |node| node["data-fit-max"] }).to eq %w[150 150]

      values["kennzahlen"] += [{ "value" => "3", "label" => "Orte" }]
      expect(doc("infografik").css(".pg-value").map { |node| node["data-fit-max"] }).to eq %w[120 120 120]
    end

    it "shows up to three complete figures on ergebnis and four on the infographic" do
      values["kennzahlen"] = (1..4).map { |index| { "value" => index.to_s, "label" => "Zahl #{index}" } } +
                             [{ "value" => "9", "label" => "" }]

      expect(doc("ergebnis").css(".pg-value").map(&:text)).to eq %w[1 2 3]
      expect(doc("infografik").css(".pg-value").map(&:text)).to eq %w[1 2 3 4]
    end

    it "shows the first complete figure on kennzahl" do
      values["kennzahlen"] = [{ "value" => "", "label" => "Leer" }, { "value" => "8", "label" => "Orte" }]

      page = doc("kennzahl")
      expect(page.at_css(".pg-k-value").text.strip).to eq "8"
      expect(page.at_css(".pg-k-label").text.strip).to eq "Orte"
    end

    it "falls back to the default headline when the saved one is blank" do
      values["headline"] = " "

      expect(doc("ergebnis").at_css("[data-fit='headline']").text.strip).to eq "Das haben Sie gesagt"
    end

    it "writes the number of participants with a German thousands separator, its unit and the period" do
      page = doc("teilnahme")

      expect(page.at_css(".pg-p-number").text.strip).to eq "1.234"
      expect(page.at_css(".pg-p-unit").text.strip).to eq "Menschen haben mitgemacht"
      expect(page.at_css(".pg-p-period").text.strip).to eq "12. Oktober bis 2. November 2026"
    end

    it "uses the singular for one participant" do
      allow(content).to receive(:participants_total).and_return(1)

      expect(doc("teilnahme").at_css(".pg-p-unit").text.strip).to eq "Mensch hat mitgemacht"
    end

    # I1: a sum over several phases counts participations, not people
    it "says Teilnahmen when several phases count" do
      allow(content).to receive(:participations?).and_return(true)

      page = doc("teilnahme")

      expect(page.at_css(".pg-p-number").text.strip).to eq "1.234"
      expect(page.at_css(".pg-p-unit").text.strip).to eq "Teilnahmen"
      expect(page.text).not_to include("Menschen")
    end

    it "words the period like the platform" do
      {
        [Date.new(2026, 10, 12), Date.new(2026, 10, 12)] => "12. Oktober 2026",
        [Date.new(2026, 10, 1), Date.new(2026, 10, 30)] => "1. bis 30. Oktober 2026",
        [Date.new(2025, 12, 1), Date.new(2026, 1, 15)] => "1. Dezember 2025 bis 15. Januar 2026"
      }.each do |dates, text|
        allow(content).to receive(:period).and_return(dates)
        expect(doc("teilnahme").at_css(".pg-p-period").text.strip).to eq text
      end
    end

    it "leaves the period out without dates" do
      allow(content).to receive(:period).and_return(nil)

      expect(doc("teilnahme").at_css(".pg-p-period")).to be_nil
    end

    it "shows „So geht es weiter“ with the saved text" do
      page = doc("weiter")

      expect(page.at_css(".pg-kicker").text.strip).to eq "So geht es weiter"
      expect(page.at_css("[data-fit='naechste_schritte']").text.strip).to eq "Der Rat entscheidet im Januar."
    end

    it "shows the logo on its tab and the header image in the band when there are any" do
      allow_any_instance_of(Press::Look).to receive(:to_h).and_return(
        "primary" => "#004a83", "on_primary" => "#ffffff",
        "header_image" => "data:image/jpeg;base64,AAAA", "logo" => "data:image/png;base64,BBBB"
      )

      page = doc("ergebnis")
      expect(page.at_css(".pg-logo-tab img")["src"]).to eq "data:image/png;base64,BBBB"
      expect(page.at_css(".pg-band-image")["href"]).to eq "data:image/jpeg;base64,AAAA"
    end

    it "draws no logo tab and no image without them" do
      page = doc("ergebnis")

      expect(page.at_css(".pg-logo-tab")).to be_nil
      expect(page.at_css(".pg-band-image")).to be_nil
    end
  end

  describe "#credit" do
    it "names the instance and is nil without a name" do
      set_setting("org_name", "Stadt Beispiel")
      expect(graphics.credit).to eq "Grafik: Stadt Beispiel"

      set_setting("org_name", "  ")
      expect(graphics.credit).to be_nil
    end
  end

  describe ".font_faces" do
    it "inlines the Fira Sans files and warns about a missing one" do
      expect(described_class.font_faces.scan("@font-face").size).to eq 4

      stub_const("#{described_class}::FONT_DIR", Rails.root.join("tmp/no-fonts-here"))
      allow(Rails.logger).to receive(:warn)

      expect(described_class.font_faces).to eq ""
      expect(Rails.logger).to have_received(:warn).with(/FiraSans-Regular\.woff2 missing/)
    end
  end

  describe "#filename" do
    it "is stem, slug and date" do
      travel_to Time.zone.local(2026, 11, 30, 10) do
        expect(graphics.filename("ergebnis")).to eq "ergebnis-neue-bibliothek-2026-11-30.png"
        expect(graphics.filename("weiter")).to eq "so-geht-es-weiter-neue-bibliothek-2026-11-30.png"
        expect(graphics.filename("infografik_grau")).to eq "infografik-graustufen-neue-bibliothek-2026-11-30.png"
      end
    end

    it "falls back to the project's name when the page has no slug" do
      projekt.update!(name: "Park am Fluss")
      allow(projekt).to receive(:page).and_return(nil)

      expect(graphics.slug).to eq "park-am-fluss"
    end
  end
end

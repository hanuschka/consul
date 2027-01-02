require "rails_helper"

describe PdfServices::ArchiveHtml do
  let(:images) { PdfServices::ArchiveImages.new(base_url: "https://city.example") }

  around { |example| I18n.with_locale(:de) { example.run } }

  def printed(html)
    Nokogiri::HTML.fragment(described_class.call(html, images: images, page_url: "https://city.example/platz"))
  end

  it "returns an empty text for an empty block" do
    expect(described_class.call(nil, images: images, page_url: "https://city.example/platz")).to eq ""
  end

  it "keeps plain text with its paragraphs" do
    expect(printed("Erster Satz.\n\nZweiter Satz.").css("p").map(&:text)).to eq ["Erster Satz.", "Zweiter Satz."]
  end

  it "opens what a control on the page opens" do
    result = printed('<a data-toggle="more">Mehr</a><div id="more" class="hide box"><p>Details</p></div>')

    expect(result.at_css("#more")["class"].split).to contain_exactly("box", "archive-expanded")
  end

  it "puts the title of a tab above its panel" do
    result = printed(<<~HTML)
      <ul class="tabs" data-tabs id="t"><li class="tabs-title"><a href="#p1">Plan A</a></li></ul>
      <div class="tabs-content"><div class="tabs-panel" id="p1"><p>Text A</p></div></div>
    HTML

    expect(result.css(".tabs")).to be_empty
    expect(result.at_css("#p1").text.squish).to eq "Plan A Text A"
  end

  it "replaces a map by a note with the address of the page" do
    note = printed("<div>{{projekt_map}}</div>").at_css(".archive-note")

    expect(note.at_css("strong").text).to eq "Karte"
    expect(note.at_css("a")["href"]).to eq "https://city.example/platz"
  end

  it "replaces a video by a link that works outside the page" do
    note = printed('<iframe src="https://www.youtube-nocookie.com/embed/abc_12-3?rel=0" title="Rede"></iframe>')
      .at_css(".archive-note")

    expect(note.at_css("strong").text).to eq "Video: Rede"
    expect(note.at_css("a")["href"]).to eq "https://www.youtube.com/watch?v=abc_12-3"
  end

  it "drops what cuts text off on paper and keeps the look" do
    style = printed('<div style="max-height: 80px; overflow: hidden; height: 50px; color: red">Text</div>')
      .at_css("div")["style"]

    expect(style).to eq "min-height: 50px; color: red"
  end

  it "names an image of another server instead of loading it" do
    result = printed('<img src="https://other.example/a.jpg" alt="Plan">')

    expect(result.css("img")).to be_empty
    expect(result.at_css(".archive-note").text).to include("Bild: Plan", "https://other.example/a.jpg")
  end

  it "gives links their full address and takes it from links that only move the page" do
    links = printed('<a href="/hilfe">Hilfe</a> <a href="#oben">Nach oben</a>').css("a")

    expect(links.map { |link| link["href"] }).to eq ["https://city.example/hilfe", nil]
  end

  it "keeps every text of the templates of the studio and leaves nothing collapsed" do
    Rails.root.glob("app/views/custom/projekts/dt_content_block_templates/**/*.html").each do |file|
      result = printed(file.read)
      text = result.text.gsub(/\s+/, "")
      headings = Nokogiri::HTML.fragment(file.read).css("h1, h2, h3, h4").map { |node| node.text.gsub(/\s+/, "") }

      expect(headings.reject { |heading| text.include?(heading) }).to be_empty, file.basename.to_s
      expect(result.css('[style*="display: none"]')).to be_empty, file.basename.to_s
    end
  end
end

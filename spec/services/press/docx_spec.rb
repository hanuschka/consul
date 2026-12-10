require "rails_helper"

describe Press::Docx do
  let(:projekt) { create(:projekt) }
  let(:ns) { { "w" => described_class::W } }

  before { projekt.page.update!(title: "Neue Bibliothek", slug: "neue-bibliothek") }

  def build(text, kind: "press_release")
    described_class.call(kind: kind, projekt: projekt, text: text)
  end

  def parts(bytes)
    result = {}
    Zip::InputStream.open(StringIO.new(bytes)) do |zip|
      while (entry = zip.get_next_entry)
        result[entry.name] = zip.read
      end
    end
    result
  end

  def document(text, **options)
    Nokogiri::XML(parts(build(text, **options)).fetch("word/document.xml"))
  end

  def paragraphs(doc)
    doc.xpath("//w:body/w:p", ns)
  end

  it "writes the five parts of the package in order" do
    names = []
    Zip::InputStream.open(StringIO.new(build("Text"))) do |zip|
      while (entry = zip.get_next_entry)
        names << entry.name
      end
    end

    expect(names).to eq ["[Content_Types].xml", "_rels/.rels", "word/_rels/document.xml.rels",
                         "word/styles.xml", "word/document.xml"]
  end

  it "starts with a bold 14 pt heading naming the kind and the project" do
    first = paragraphs(document("Text")).first

    expect(first.text).to eq "Pressemitteilung – Neue Bibliothek"
    expect(first.at_xpath(".//w:b", ns)).to be_present
    expect(first.at_xpath(".//w:sz", ns)["w:val"]).to eq "28"
  end

  it "names the three kinds" do
    expect(paragraphs(document("x", kind: "amtsblatt")).first.text).to eq "Text fürs Amtsblatt – Neue Bibliothek"
    expect(paragraphs(document("x", kind: "social_post")).first.text).to eq "Social-Media-Post – Neue Bibliothek"
  end

  it "uses the project name when the page has no title" do
    projekt.update!(name: "Interner Name")
    allow(projekt).to receive(:page).and_return(nil)

    expect(paragraphs(document("x")).first.text).to eq "Pressemitteilung – Interner Name"
  end

  it "makes a paragraph per block between blank lines" do
    paras = paragraphs(document("a\n\nb"))

    expect(paras.size).to eq 3
    expect(paras[1].text).to eq "a"
    expect(paras[2].text).to eq "b"
  end

  it "keeps a single newline as a line break" do
    paras = paragraphs(document("a\nb"))

    expect(paras.size).to eq 2
    expect(paras[1].xpath(".//w:br", ns).size).to eq 1
    expect(paras[1].text).to eq "ab"
  end

  it "escapes & and < and keeps the text readable" do
    raw = parts(build("Rock & Roll <b>fett</b>")).fetch("word/document.xml")

    expect(raw).to include("Rock &amp; Roll &lt;b&gt;fett&lt;/b&gt;")
    expect(Nokogiri::XML(raw, &:strict).text).to include("Rock & Roll <b>fett</b>")
  end

  it "strips control characters and keeps the XML well-formed" do
    raw = parts(build("a\u0000b\u0008c\u000Bd￾e")).fetch("word/document.xml")

    expect { Nokogiri::XML(raw, &:strict) }.not_to raise_error
    expect(raw).to include(">abcde<")
  end

  it "survives invalid UTF-8 bytes" do
    raw = parts(build("a\xED\xA0\x80b".dup.force_encoding("UTF-8"))).fetch("word/document.xml")

    expect { Nokogiri::XML(raw, &:strict) }.not_to raise_error
    expect(raw).to include(">ab<")
  end

  it "preserves spaces and sets Arial 11 pt, German and A4" do
    files = parts(build("  zwei  Leerzeichen  "))

    expect(files["word/document.xml"]).to include('xml:space="preserve"')
    expect(files["word/styles.xml"]).to include('w:ascii="Arial"', 'w:val="22"', 'w:lang w:val="de-DE"')
    expect(files["word/document.xml"]).to include('w:w="11906" w:h="16838"', 'w:top="1417"', 'w:bottom="1134"')
  end

  it "builds a heading-only document for an empty text" do
    expect(paragraphs(document("")).size).to eq 1
    expect(paragraphs(document(nil)).size).to eq 1
  end

  it "raises for an unknown kind" do
    expect { build("x", kind: "tweet") }.to raise_error(KeyError)
  end
end

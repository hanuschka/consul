require "rails_helper"

describe Projekts::Exporting::StoredMarkdownFileRewriter do
  let(:stored) { "/rails/active_storage/blobs/redirect/abc" }
  let(:placeholder) { "https://placehold.co/1200x500" }

  it "keeps the Markdown around HTML tags and links to other sites as it is" do
    markdown = "# Title\n\n> Quote & more\n\n<a href=\"https://example.org\">Link</a>\n\n" \
               "[Site](https://example.org/a_(b) \"More\")\n\nA < B\n"

    expect(described_class.call(markdown)).to eq markdown
  end

  it "replaces every image with a placeholder" do
    markdown = "![Plan](#{stored}/plan.png \"Site plan\") ![](https://example.org/a.png)\n" \
               "<img src=\"#{stored}/b.png\" alt=\"Map\">"

    result = described_class.call(markdown)

    expect(result).to include("![Plan](#{placeholder} \"Site plan\") ![](#{placeholder})")
    expect(result).to include("alt=\"Map\"")
    expect(result.scan(placeholder).size).to eq 3
    expect(result).not_to include(stored)
  end

  it "makes links to stored files inert and keeps their text" do
    markdown = "[File](#{stored}/plan(1).pdf) and <a href=\"#{stored}/x.pdf\" class=\"file\">other</a>\n" \
               "[![Plan](#{stored}/plan.png)](#{stored}/plan.pdf)\n" \
               "<https://city.example#{stored}/x.pdf>\n\n[ref]: #{stored}/y.pdf\n"

    expect(described_class.call(markdown)).to eq(
      "File and <a class=\"file\">other</a>\n![Plan](#{placeholder})\n\n\n[ref]: #{placeholder}\n"
    )
  end

  it "changes nothing when it runs a second time on arrival" do
    markdown = "> [![Plan](#{stored}/a.png)](#{stored}/a.pdf)\n<img src=\"#{stored}/b.png\">"
    once = described_class.call(markdown)

    expect(described_class.call(once)).to eq once
  end
end

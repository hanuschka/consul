require "rails_helper"

describe HtmlBlocks do
  describe ".parse" do
    it "returns no blocks for nil and blank input" do
      expect(HtmlBlocks.parse(nil)).to eq []
      expect(HtmlBlocks.parse("  ")).to eq []
    end

    it "reads headings of every level and paragraphs" do
      blocks = HtmlBlocks.parse("<h1>Title</h1><h4>Section</h4><p>Body text</p>")

      expect(blocks).to eq [
        HtmlBlocks::Heading.new("Title", 1),
        HtmlBlocks::Heading.new("Section", 4),
        HtmlBlocks::Paragraph.new("Body text")
      ]
    end

    it "numbers ordered list items and honours the start attribute" do
      blocks = HtmlBlocks.parse('<ol start="3"><li>Third</li><li>Fourth</li></ol><ol><li>First</li></ol>')

      expect(blocks.map { it.items.map(&:label) }).to eq [["3. Third", "4. Fourth"], ["1. First"]]
    end

    it "reads nested lists once, one level deeper" do
      html = "<ol><li>First<ul><li>Nested <strong>point</strong></li></ul></li><li>Second</li></ol>"

      items = HtmlBlocks.parse(html).sole.items

      expect(items).to eq [
        HtmlBlocks::ListItem.new("1.", "First", 0),
        HtmlBlocks::ListItem.new("•", "Nested point", 1),
        HtmlBlocks::ListItem.new("2.", "Second", 0)
      ]
    end

    it "reads a list nested directly in a list as one level deeper" do
      items = HtmlBlocks.parse("<ul><li>Outer</li><ul><li>Inner</li></ul></ul>").sole.items

      expect(items.map { [it.text, it.depth] }).to eq [["Outer", 0], ["Inner", 1]]
    end

    it "reads a list item outside of a list as a bullet item" do
      expect(HtmlBlocks.parse("<li>Stray item</li>").sole.items.map(&:label)).to eq ["• Stray item"]
    end

    it "reads table rows and flags header rows" do
      html = "<table><thead><tr><th>Topic</th><th>Votes</th></tr></thead>" \
             "<tbody><tr><td>Parks</td><td>12</td></tr><tr><th>Total</th><th>12</th></tr></tbody></table>"

      rows = HtmlBlocks.parse(html).sole.rows

      expect(rows.map(&:text)).to eq ["Topic | Votes", "Parks | 12", "Total | 12"]
      expect(rows.map(&:header)).to eq [true, false, true]
    end

    it "merges top-level text and inline elements into one paragraph" do
      blocks = HtmlBlocks.parse("Loose <strong>bold</strong> and <a href='#'>linked</a> words<p>Next</p>")

      expect(blocks).to eq [HtmlBlocks::Paragraph.new("Loose bold and linked words"), HtmlBlocks::Paragraph.new("Next")]
    end

    it "reads into wrappers with block children and reads other elements as paragraphs" do
      html = "<div><blockquote><p>Quoted</p></blockquote><h5>Inside</h5></div><section>Plain section</section>" \
             "<custom-box>Unknown tag</custom-box>"

      expect(HtmlBlocks.parse(html)).to eq [
        HtmlBlocks::Paragraph.new("Quoted"),
        HtmlBlocks::Heading.new("Inside", 5),
        HtmlBlocks::Paragraph.new("Plain section"),
        HtmlBlocks::Paragraph.new("Unknown tag")
      ]
    end

    it "skips comments, scripts and styles" do
      html = "<p>Kept</p><!-- note --><script>alert(1)</script><style>p {}</style>"

      expect(HtmlBlocks.parse(html)).to eq [HtmlBlocks::Paragraph.new("Kept")]
    end

    it "turns line breaks into new lines and collapses other whitespace" do
      paragraph = HtmlBlocks.parse("<p>First\u00A0line\n   continues<br>second   line</p>").sole

      expect(paragraph.text).to eq "First line continues\nsecond line"
    end

    it "keeps the lines of preformatted text" do
      expect(HtmlBlocks.parse("<pre>one\n  two</pre>").sole.text).to eq "one\ntwo"
    end

    it "drops empty blocks" do
      expect(HtmlBlocks.parse("<p> </p><ul><li></li></ul><h3></h3><table><tr><td></td></tr></table>")).to eq []
    end
  end
end

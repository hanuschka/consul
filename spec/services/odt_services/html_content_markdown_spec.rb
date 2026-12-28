require "rails_helper"

describe OdtServices::HtmlContentMarkdown do
  it "writes headings, paragraphs, nested lists and table rows as separate markdown blocks" do
    html = "<h3>Findings</h3><p>First line<br>second line</p>" \
           "<ol start=\"2\"><li>Step<ul><li>Nested point</li></ul></li><li>Next step</li></ol>" \
           "<table><tr><th>Topic</th><th>Votes</th></tr><tr><td>Parks</td><td>12</td></tr></table>"

    expect(described_class.call(html)).to eq <<~MARKDOWN.chomp
      **Findings**

      First line\\
      second line

      2. Step
          - Nested point
      3. Next step

      **Topic \\| Votes**

      Parks \\| 12
    MARKDOWN
  end

  it "escapes ASCII punctuation and leaves other characters alone" do
    expect(described_class.escape("@user paid $5 for 1. *a* „Grüße“"))
      .to eq "\\@user paid \\$5 for 1\\. \\*a\\* „Grüße“"
  end
end

require "rails_helper"

describe Newsletters::PlainTextBody do
  it "turns the layout tables, links, images and lists of a newsletter into readable text" do
    html = <<~HTML
      <table>
        <tr><td><h2>Neues aus dem Rathaus</h2></td></tr>
        <tr>
          <td>
            <p>Der Haushalt 2027 liegt aus.</p>
            <p>Alle Unterlagen finden Sie <a href="https://rathaus.example/haushalt">im Portal</a>.</p>
          </td>
        </tr>
      </table>
      <img src="https://rathaus.example/markt.jpg" alt="Marktplatz im Herbst">
      <ul>
        <li>Bürgersprechstunde am 14. Januar</li>
        <li>Fragen an <a href="mailto:rathaus@example.org">rathaus@example.org</a></li>
      </ul>
    HTML

    expect(described_class.call(html)).to eq <<~TEXT.strip
      Neues aus dem Rathaus

      Der Haushalt 2027 liegt aus.

      Alle Unterlagen finden Sie im Portal (https://rathaus.example/haushalt).

      Marktplatz im Herbst

      • Bürgersprechstunde am 14. Januar
      • Fragen an rathaus@example.org
    TEXT
  end

  it "is empty without content" do
    expect(described_class.call(nil)).to eq ""
  end
end

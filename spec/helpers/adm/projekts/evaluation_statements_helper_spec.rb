require "rails_helper"

describe Adm::Projekts::EvaluationStatementsHelper do
  def marks(text, *ranges)
    statements = ranges.map { EvaluationStatement.new(start_pos: it.begin, end_pos: it.end) }
    html = Capybara.string(helper.evaluation_statements_text(text, statements))
    html.all("mark").map { |mark| [mark.native.children.first.text, mark.find("sup").text] }
  end

  let(:text) { "Eins. Zwei. Drei." }

  it "marks the passage and carries its number" do
    expect(marks(text, 6...11)).to eq([["Zwei.", "1"]])
  end

  it "shows both numbers on a passage with two statements" do
    expect(marks(text, 0...5, 0...5)).to eq([["Eins.", "1, 2"]])
  end

  it "cuts overlapping passages into valid pieces" do
    expect(marks(text, 0...11, 6...17)).to eq([["Eins. ", "1"], ["Zwei.", "1, 2"], [" Drei.", "2"]])
  end

  it "does not mark the space between two passages on its own" do
    expect(marks(text, 0...11, 0...5, 6...11)).to eq([["Eins.", "1, 2"], ["Zwei.", "1, 3"]])
  end

  it "keeps the whole text and escapes it" do
    text = "Vorher. <script>alert(1)</script> Nachher."
    html = helper.evaluation_statements_text(text, [EvaluationStatement.new(start_pos: 8, end_pos: 33)])

    expect(html).to be_html_safe
    expect(html).not_to include("<script>")
    expect(html).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
    expect(Capybara.string(html).text).to start_with("Vorher. <script>").and end_with(" Nachher.")
  end

  it "returns an empty text as it is" do
    expect(helper.evaluation_statements_text("", [])).to eq("")
  end
end

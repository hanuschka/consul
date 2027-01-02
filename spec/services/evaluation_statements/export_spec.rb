require "rails_helper"

describe EvaluationStatements::Export, :evaluation_statements do
  let(:phase) { create(:proposal_phase, projekt: create(:projekt, name: "Seepark")) }
  let(:theme) do
    phase.evaluation_themes.create!(title: "Schatten",
                                    summary: "Es fehlen Bäume.\n\nIm Sommer ist es zu heiß.",
                                    response: "Wir pflanzen im Herbst.", approved_at: Time.current)
  end
  let(:draft) { phase.evaluation_themes.create!(title: "Wege") }

  around { |example| I18n.with_locale(:de) { example.run } }

  before do
    read_proposal(phase, "Mehr Bäume", theme: theme, description: "<p>Bitte *viele* Bäume pflanzen.</p>")
    read_proposal(phase, "Breite Wege", theme: draft, description: "Die Wege sind zu schmal.")
    read_proposal(phase, "Lob", description: "Schöner Park.")
    read_proposal(phase, "Verworfen", theme: theme, description: "Unsinn.")
    statement("Verworfen").update!(dismissed_at: Time.current)
    read_proposal(phase, "Verborgen", theme: theme, description: "Geheimer Text.").hide
  end

  def export(format)
    described_class.call(phase, format)
  end

  def csv
    CSV.parse(export("csv").data, col_sep: ";")
  end

  def text_of(format)
    data = StringIO.new(export(format).data)

    case format
    when "pdf" then PDF::Reader.new(data).pages.map(&:text).join("\n")
    when "docx" then Docx::Document.new(data).text
    when "odt"
      Nokogiri::XML(Zip::File.open_buffer(data).read("content.xml")).text
    end.gsub(/\s+/, " ")
  end

  it "writes one line per statement with its theme, kind, summary, passage and link" do
    expect(csv.first).to eq(["Thema", "Art", "Kurzfassung", "Stelle", "Link"])
    expect(csv.drop(1).map { it.first(4) }).to eq([
      ["Schatten", "Problem", "Mehr Bäume", "Bitte *viele* Bäume pflanzen."],
      ["Wege", "Problem", "Breite Wege", "Die Wege sind zu schmal."],
      ["Nicht zugeordnet", "Problem", "Lob", "Schöner Park."]
    ])
    proposal = statement("Mehr Bäume").evaluation_source.source
    expect(csv.second.last).to end_with("/proposals/#{proposal.to_param}")
  end

  it "writes no formula into the table" do
    theme.update!(title: "=1+1")
    statement("Mehr Bäume").update!(label: "@SUM(A1)")

    expect(csv.second).to start_with("^1+1", "Problem", "^SUM(A1)")
  end

  %w[pdf docx odt].each do |format|
    it "prints themes, texts, passages and what has no theme as #{format}" do
      text = text_of(format)

      expect(text).to include("Aussagen nach Themen - Seepark", "3 Aussagen", "2 Themen")
      expect(text).to include("1. Schatten").and include("1 Aussage von 1 Person")
      expect(text).to include("Im Sommer ist es zu heiß.", "Was daraus folgt: Wir pflanzen im Herbst.")
      expect(text).to include("Mehr Bäume").and include("„Bitte *viele* Bäume pflanzen.“")
      expect(text).to include("2. Wege").and include("3. Nicht zugeordnet")
      expect(text.scan("Noch nicht freigegeben").size).to eq(1)
      expect(text).not_to match(/Unsinn|Geheimer|Verborgen|Verworfen/)
    end
  end

  it "leaves out a theme whose contributions no longer count" do
    draft.update!(summary: "Die Wege sind eng.")
    statement("Breite Wege").evaluation_source.source.hide

    text = text_of("docx")

    expect(text).to include("1 Thema").and include("2. Nicht zugeordnet")
    expect(text).not_to match(/Die Wege sind eng|0 Aussagen/)
  end

  it "names nobody" do
    author = statement("Mehr Bäume").evaluation_source.source.author

    expect(text_of("docx")).not_to include(author.username)
    expect(export("csv").data).not_to include(author.username)
  end

  it "links comments and budget investments" do
    comment_phase = create(:comment_phase)
    comment = create(:comment, commentable: comment_phase, body: "Zu laut hier.")
    source = comment_phase.evaluation_sources.create!(
      source: comment, status: :done, text_digest: EvaluationStatements::ContributionText.new(comment).digest
    )
    source.evaluation_statements.create!(start_pos: 0, end_pos: 5, kind: :problem, label: "Lärm")

    data = EvaluationStatements::Export.call(comment_phase, "csv").data

    expect(CSV.parse(data, col_sep: ";").second.last).to end_with("/comments/#{comment.id}")
  end

  it "knows no other format" do
    expect(export("xlsx")).to be_nil
    expect(export(nil)).to be_nil
  end

  it "keeps each kind together with its first statement in the PDF" do
    12.times do |i|
      other = phase.evaluation_themes.create!(title: "Thema #{i}", summary: "Ein Satz.\n\n" * i)
      read_proposal(phase, "Idee #{i}", theme: other, description: "Bitte umsetzen.")
    end

    pages = PDF::Reader.new(StringIO.new(export("pdf").data)).pages
    last_lines = pages.map { |page| page.text.lines.map(&:strip).reject { it.blank? || it.start_with?("Seite") }.last }

    expect(last_lines).not_to include(match(/\AProblem \(\d+\)\z/))
  end

  it "copes with a long title, a long passage and a phase without statements" do
    theme.update!(title: "Schatten #{"und Ruhe " * 12}".strip)
    read_proposal(phase, "Lang", theme: theme, description: "Sehr lange Stelle. " * 300)

    expect(text_of("pdf")).to include("Sehr lange Stelle.")
    expect(EvaluationStatements::Export.call(create(:proposal_phase), "pdf").data).to start_with("%PDF")
  end
end

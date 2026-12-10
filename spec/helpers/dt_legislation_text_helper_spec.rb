require "rails_helper"

# The text participation of a project page (galerie/textbeteiligung): the text as the
# administration wrote it, its passages as quotes and the way back to a passage in the text.
describe DtLegislationTextHelper do
  let(:projekt) { Projekt.create!(name: "Leitlinien", activated: true) }
  let(:phase) { projekt.projekt_phases.create!(type: "ProjektPhase::LegislationPhase", active: true) }
  let(:body) { "# Leitlinien\n\n## 1. Ziel\n\nDie Stadt beteiligt ihre Bürgerinnen und Bürger frühzeitig.\n\n### 1.1 Ausnahmen\n\nNicht bei Gesetzen." }
  let(:draft_version) do
    phase.reload.legislation_process.draft_versions.create!(title: "Entwurf", body: body, status: "published")
  end

  def annotation(quote: "beteiligt ihre Bürgerinnen", start: 10, finish: 36)
    Legislation::Annotation.create!(draft_version: draft_version, author: create(:user), text: "Gut so.", quote: quote,
                                    ranges: [{ "start" => "/p[1]", "startOffset" => start,
                                               "end" => "/p[1]", "endOffset" => finish }])
  end

  describe "#dt_legislation_text_body" do
    it "counts every heading one level lower and keeps its tag, which the stored passages point at" do
      text = Capybara.string(helper.dt_legislation_text_body(draft_version))

      expect(text).to have_css("h1[aria-level='2']", text: "Leitlinien")
      expect(text).to have_css("h2[aria-level='3']", text: "1. Ziel")
      expect(text).to have_css("h3[aria-level='4']", text: "1.1 Ausnahmen")
      expect(text).to have_css("p", text: "Die Stadt beteiligt ihre Bürgerinnen und Bürger frühzeitig.")
    end
  end

  describe "#dt_legislation_quote" do
    it "shortens a long passage at a word" do
      long = annotation(quote: "Wort " * 80, start: 0, finish: 10)

      quote = helper.dt_legislation_quote(long)

      expect(quote.length).to be <= DtLegislationTextHelper::QUOTE_LENGTH
      expect(quote).to end_with("Wort …")
    end
  end

  describe "#dt_legislation_context" do
    it "shows the passage in its sentence, the passage marked" do
      context = Capybara.string(helper.dt_legislation_context(annotation))

      expect(context).to have_css(".annotator-hl", text: "beteiligt ihre Bürgerinnen")
      expect(context).to have_text("Die Stadt beteiligt ihre Bürgerinnen und Bürger frühzeitig.")
    end
  end

  describe "#dt_legislation_passage_path" do
    it "leads to the project page with the version of the passage and the passage as anchor" do
      passage = annotation

      path = helper.dt_legislation_passage_path(passage)

      expect(path).to start_with("/#{projekt.page.slug}?")
      expect(path).to include("projekt_phase_id=#{phase.id}")
      expect(path).to include("text_draft_version_id=#{draft_version.id}")
      expect(path).to end_with("#annotation-id-#{passage.id}")
    end
  end
end

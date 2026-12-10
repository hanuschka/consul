# The text participation of a project page (phase "Textbeteiligung", galerie/textbeteiligung,
# decided 06.12.2026): the text in a card, beside it a column with the contents and the
# comments of a passage.
module DtLegislationTextHelper
  QUOTE_LENGTH = 220

  # The text as the administration wrote it. Its headings count one level lower for screen
  # readers, because the phase has a heading of its own. The tags stay as they are: the stored
  # passages address the text by tag and position (/p[2], /h2[1]).
  def dt_legislation_text_body(draft_version)
    fragment = Nokogiri::HTML::DocumentFragment.parse(AdminLegislationSanitizer.new.sanitize(draft_version.body_html))

    fragment.css("h1, h2, h3, h4, h5, h6").each do |heading|
      heading["aria-level"] = (heading.name.delete("h").to_i + 1).to_s
    end

    fragment.to_html.html_safe
  end

  def dt_legislation_quote(annotation)
    truncate(annotation.quote.to_s.squish, length: QUOTE_LENGTH, separator: " ", omission: " …")
  end

  # The passage in its sentence, the passage itself marked (stored when it was created).
  def dt_legislation_context(annotation)
    sanitize(annotation.context).presence || dt_legislation_quote(annotation)
  end

  # The project page with the text of the passage's version; the script there opens the
  # passage and its comments.
  def dt_legislation_passage_path(annotation)
    draft_version = annotation.draft_version

    page_path(draft_version.process.projekt.page.slug,
              projekt_phase_id: draft_version.projekt_phase.id,
              text_draft_version_id: draft_version.id,
              anchor: "annotation-id-#{annotation.id}")
  end
end

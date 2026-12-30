# Titles and summaries are the model's own words and end up in reports, so they
# are checked before they are stored: personal data is removed, nothing may copy
# a citizen, and a figure must come from the statements. "Tempo 30" stays, "12
# Personen" goes: every count is made by the server.
class EvaluationStatements::Wording
  # This many consecutive words shared with a contribution copy its author.
  COPY_WORDS = 6
  SUMMARY_MAX = 600

  # The block returns the texts of the contributions. It is only called for a
  # wording that is long enough to copy one.
  def initialize(labels, &texts)
    @labels = labels
    @texts = texts
  end

  # Nil when nothing usable is left.
  def title(value, max:)
    title = scrubbed(value).delete_suffix(".")

    title.truncate(max, separator: " ", omission: "…").presence if faithful?(title)
  end

  def summary(value)
    sentences = EvaluationStatements::Segmenter.call(scrubbed(value)).map(&:text).select { faithful?(it) }
    summary = sentences.join(" ").truncate(SUMMARY_MAX, separator: " ", omission: "…")

    summary.presence unless copied?(summary)
  end

  private

    def scrubbed(value)
      ::Mitmachbox::OpenAnswerScrubber.scrub(value.to_s).text.squish
    end

    def faithful?(text)
      (figures(text) - known_figures).empty? && !copied?(text)
    end

    def figures(text)
      text.scan(/\d+/)
    end

    def known_figures
      @known_figures ||= @labels.flat_map { figures(it) }.uniq
    end

    def copied?(text)
      words(text).each_cons(COPY_WORDS).any? do |run|
        contributions.any? { it.include?(" #{run.join(" ")} ") }
      end
    end

    def contributions
      @contributions ||= @texts.call.map { " #{words(it).join(" ")} " }
    end

    def words(text)
      text.downcase.scan(/[\p{L}\p{N}]+/)
    end
end

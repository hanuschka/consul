# What a citizen wrote, as the evaluation reads it: without markup, one line per
# paragraph or list item, no blank lines. The positions of a statement count in
# #text, so the page has to cut its passages out of the same text.
#
# It is read in the language it was written in, whatever language the admin or
# the job runs in: a machine translation is not the citizen's own wording, and
# the digest would differ from one reader to the next.
class EvaluationStatements::ContributionText
  # A line break in the source of marked-up text is only a space.
  MARKUP = /<(?:p|br|div|li|ul|ol|h[1-6])\b/i
  # Dropped with their content. Everything else that looks like a tag loses only
  # the tag: in "Mail an <max@example.org> bitte" the rest is still text.
  NO_TEXT = "script, style, template, iframe, object, noscript".freeze

  def initialize(resource)
    @resource = resource
  end

  # Nil for a comment, which has none.
  def title
    @title ||= read(:title)&.then { plain(it).squish.presence } unless comment?
  end

  def text
    @text ||= plain(read(comment? ? :body : :description))
      .each_line.map(&:squish).reject(&:empty?).join("\n")
  end

  # Changes with every edit that changes what the model gets to read.
  def digest
    Digest::SHA256.hexdigest("#{title}\n\n#{text}")
  end

  private

    def comment?
      @resource.is_a?(::Comment)
    end

    def read(attribute)
      written_first.lazy.filter_map { it.public_send(attribute).presence }.first ||
        @resource.public_send(attribute)
    end

    # Like MachineTranslation.authored_locale, but on the loaded translations.
    def written_first
      @written_first ||= @resource.translations.select(&:persisted?).sort_by { [it.created_at, it.id] }
    end

    def plain(value)
      html = value.to_s
      html = html.gsub(/[[:space:]]*\n[[:space:]]*/, " ") if html.match?(MARKUP)

      fragment = Loofah.fragment(html)
      fragment.css(NO_TEXT).remove
      fragment.to_text(encode_special_chars: false)
    end
end

class Projekts::Exporting::StoredMarkdownFileRewriter
  STORED_FILE_PATH = Projekts::Exporting::StoredFileRewriter::STORED_FILE_PATH
  PLACEHOLDER_URL = [
    Projekts::Exporting::StoredFileRewriter::PLACEHOLDER_HOST,
    "#{Projekts::Exporting::StoredFileRewriter::DEFAULT_WIDTH}x" \
    "#{Projekts::Exporting::StoredFileRewriter::DEFAULT_HEIGHT}"
  ].join("/").freeze

  ADDRESS = /<[^<>\n]*>|(?:[^\s()<>]|\([^\s()]*\))+/
  TITLE = /\s+(?:"[^"\n]*"|'[^'\n]*')/
  IMAGE = /!\[([^\[\]]*)\]\(\s*#{ADDRESS}(#{TITLE})?\s*\)/
  LINK = /(?<!!)\[((?:[^\[\]]|\[[^\[\]]*\])*)\]\(\s*(#{ADDRESS})#{TITLE}?\s*\)/
  DEFINITION = /^( {0,3}\[[^\[\]\n]+\]:[ \t]*)(\S+)/
  AUTOLINK = %r{<https?://[^<>\s]+>}i
  HTML_TAG = /<[a-z][a-z0-9]*\s(?:[^<>"']|"[^"]*"|'[^']*')*>/i
  HTML_ATTRIBUTE = /\s+[a-z][a-z0-9-]*\s*=\s*(?:"[^"]*"|'[^']*'|[^\s"'>]+)/i

  def self.call(markdown)
    new(markdown).call
  end

  def initialize(markdown)
    @markdown = markdown
  end

  def call
    return markdown if markdown.blank?

    markdown
      .gsub(IMAGE) { "![#{$1}](#{PLACEHOLDER_URL}#{$2})" }
      .gsub(LINK) { |link| stored?($2) ? $1 : link }
      .gsub(DEFINITION) { |definition| stored?($2) ? "#{$1}#{PLACEHOLDER_URL}" : definition }
      .gsub(AUTOLINK) { |link| stored?(link) ? "" : link }
      .gsub(HTML_TAG) { |tag| rewrite_tag(tag) }
  end

  private

    attr_reader :markdown

    def stored?(address)
      address.match?(STORED_FILE_PATH)
    end

    def rewrite_tag(tag)
      return Projekts::Exporting::StoredFileRewriter.call(tag) if tag.match?(/\A<img\s/i)

      tag.gsub(HTML_ATTRIBUTE) { |attribute| stored?(attribute) ? "" : attribute }
    end
end

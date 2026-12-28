# Points the phase links inside one stored text at the phases of a copy.
#
# A phase is always addressed by the projekt_phase_id in the query, whatever
# page the link goes through, so the id decides. It only means something on the
# instance the text came from: a link to any other host keeps its address, even
# if the number in it happens to be one of ours.
#
# Works on the address itself rather than on parsed HTML, so it serves a content
# block, a translation and a bare link column alike and leaves every other byte
# of the text as it was.
class Projekts::Copying::PhaseLinkRewriter
  PARAMETER = "projekt_phase_id=".freeze

  # Whatever cannot be part of an address ends it. Matching runs of the rest
  # keeps the scan linear, also over a text with an image embedded as data.
  ADDRESS = /[^\s"'<>()]+/
  PHASE_ID = /((?:[?&]|&amp;)projekt_phase_id=)(\d+)/
  ORIGIN = %r{\A(?:https?:)?//([^/?#]+)}i

  def initialize(id_map:, source_slug:, source_hosts:, copy_slug:, copy_base_url:)
    @id_map = id_map
    @source_slug = source_slug
    @source_hosts = Array(source_hosts).compact_blank.map { |host| normalize(host) }
    @copy_slug = copy_slug
    @copy_base_url = copy_base_url.to_s.chomp("/")
  end

  def call(text)
    return text if text.blank? || text.exclude?(PARAMETER)

    text.gsub(ADDRESS) do |address|
      address.include?(PARAMETER) ? rewrite_address(address) : address
    end
  end

  private

    attr_reader :id_map, :source_slug, :source_hosts, :copy_slug, :copy_base_url

    def rewrite_address(address)
      host = address[ORIGIN, 1]
      return address if host.present? && source_hosts.exclude?(normalize(host))

      rewritten = address.sub(PHASE_ID) do
        copy_id = id_map.copy_id_for(ProjektPhase, Regexp.last_match(2).to_i)
        return address if copy_id.blank?

        "#{Regexp.last_match(1)}#{copy_id}"
      end
      return address if rewritten == address

      path, separator, query = rewritten.partition("?")
      path = path.sub(ORIGIN, copy_base_url) if host.present?

      "#{rewrite_slug(path)}#{separator}#{query}"
    end

    def rewrite_slug(path)
      return path if source_slug.blank? || copy_slug.blank?

      path.sub(%r{/#{Regexp.escape(source_slug)}/?\z}) { "/#{copy_slug}" }
    end

    def normalize(host)
      host.downcase.delete_prefix("www.")
    end
end

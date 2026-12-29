require "mitmachbox/error"

class Mitmachbox::Resources::Base
  def initialize(client)
    @client = client
  end

  private

    attr_reader :client

    # Ids reach these resources straight from request params. Percent-encode
    # every interpolated path segment so a crafted id (containing "/", "..",
    # "?"…) can't escape the intended path and reach other API endpoints with
    # the org-wide token. "." and ".." survive encoding and would still move
    # up the path, so they are refused as not found before any request.
    def segment(value)
      encoded = ERB::Util.url_encode(value.to_s)
      raise Mitmachbox::NotFoundError, "Invalid path segment" if %w[. ..].include?(encoded)

      encoded
    end
end

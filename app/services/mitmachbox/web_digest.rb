# A day digest of a participant's connection and browser, sent with every
# Mitmachbox answer from the project page (client_digest), so the platform's
# duplicate check can mark many unconfirmed answers from one of them, as it
# does for its own public page: an HMAC of IP address and User-Agent under a
# random salt of the Berlin day. The IP address never leaves Consul. The salt
# lives in the shared cache for two days only, after which a digest leads
# back to nothing. Without a shared cache each call gets a new salt and the
# digests simply never match.
class Mitmachbox::WebDigest
  KEEP = 2.days

  def self.for(ip, user_agent, at: Time.current)
    day = at.in_time_zone("Berlin").to_date
    OpenSSL::HMAC.hexdigest("SHA256", salt_of(day), "#{ip}|#{user_agent}")[0, 32]
  end

  def self.salt_of(day)
    Rails.cache.fetch("mitmachbox/web_digest_salt/#{day.iso8601}", expires_in: KEEP) { SecureRandom.hex(32) }
  end
end

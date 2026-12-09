# Wrong Teilnahmecodes, counted per session and per IP in Rails.cache. The
# platform limits guesses on its own public page but not on the integration
# endpoint, and the code space is small (8 digits from 1 to 5, 5^8), so
# Consul throttles: past a limit within its period (a fixed window from the
# first refusal) no further code is passed on. A session gets 10 per 10
# minutes, an IP 50 per hour: more, as event Wi-Fi and city networks put many
# citizens behind one address, and longer, so a guesser cannot just wait out
# a short window. IPv6 addresses count per /64, the usual size of one network.
class Mitmachbox::AccessCodeThrottle
  SESSION_LIMIT = 10
  SESSION_PERIOD = 10.minutes
  IP_LIMIT = 50
  IP_PERIOD = 1.hour
  SESSION_KEY = :mitmachbox_code_throttle_id

  def initialize(session:, ip:)
    @session = session
    @ip = ip
  end

  def blocked?
    counters.any? { |key, (limit, _period)| Rails.cache.read(key, raw: true).to_i >= limit }
  end

  def record_failure!
    counters.each { |key, (_limit, period)| Rails.cache.increment(key, 1, expires_in: period) }
  end

  private

    def counters
      {
        "mitmachbox/access_code_failures/ip/#{ip_key}" => [IP_LIMIT, IP_PERIOD],
        "mitmachbox/access_code_failures/session/#{session_id}" => [SESSION_LIMIT, SESSION_PERIOD]
      }
    end

    def ip_key
      address = IPAddr.new(@ip.to_s)
      address.ipv6? ? "#{address.mask(64)}/64" : address.to_s
    rescue IPAddr::Error
      @ip.to_s
    end

    def session_id
      @session[SESSION_KEY] ||= SecureRandom.hex(16)
    end
end

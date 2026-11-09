# Wrong Teilnahmecodes, counted per session and per IP in Rails.cache. The
# platform limits guesses on its own public page but not on the integration
# endpoint, and the code space is small (8 digits from 1 to 5, 5^8), so
# Consul throttles: after LIMIT refusals within PERIOD (a fixed window from
# the first refusal) no further code is passed on.
class Mitmachbox::AccessCodeThrottle
  LIMIT = 10
  PERIOD = 10.minutes
  SESSION_KEY = :mitmachbox_code_throttle_id

  def initialize(session:, ip:)
    @session = session
    @ip = ip
  end

  def blocked?
    keys.any? { |key| Rails.cache.read(key, raw: true).to_i >= LIMIT }
  end

  def record_failure!
    keys.each { |key| Rails.cache.increment(key, 1, expires_in: PERIOD) }
  end

  private

    def keys
      ["mitmachbox/access_code_failures/ip/#{@ip}",
       "mitmachbox/access_code_failures/session/#{session_id}"]
    end

    def session_id
      @session[SESSION_KEY] ||= SecureRandom.hex(16)
    end
end

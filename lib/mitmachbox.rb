module Mitmachbox
  # The most characters of a free-text answer (OpenAnswer::TEXT_MAX on the
  # platform).
  OPEN_ANSWER_TEXT_MAX = 500

  # The answer keys under the box's screen. A question with more options
  # cannot be answered on the drawn box, so its survey offers no Tafel view.
  BOX_KEYS = 5

  # The wall clock of every box: time windows, dates and the next-sync note
  # are in German time, whatever the instance's own time zone.
  TIME_ZONE = "Europe/Berlin".freeze

  def self.time_zone
    ActiveSupport::TimeZone[TIME_ZONE]
  end

  def self.config
    Rails.application.secrets.mitmachbox || {}
  end

  def self.base_url
    config[:base_url]
  end

  def self.org_id
    config[:org_id]
  end

  def self.client_id
    config[:client_id]
  end

  def self.client_secret
    config[:client_secret]
  end

  def self.participant_key(user_id:, survey_version_id:)
    OpenSSL::HMAC.hexdigest(
      "SHA256",
      Rails.application.secret_key_base,
      "mitmachbox-participant:#{user_id}:#{survey_version_id}"
    )
  end

  def self.configured?
    base_url.present? && org_id.present? && client_id.present? && client_secret.present?
  end
end

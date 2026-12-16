class Sms::Gateway
  ADAPTERS = {
    "esendex" => "Sms::Adapters::Esendex",
    "log" => "Sms::Adapters::Log"
  }.freeze

  DEFAULT_DAILY_LIMIT = 100
  DEFAULT_MONTHLY_LIMIT = 1_000

  def self.deliver(to:, text:)
    adapter_class = ADAPTERS[provider]
    limit = SmsDeliveryCount.reserve(daily_limit: daily_limit, monthly_limit: monthly_limit) if adapter_class
    return refuse(limit) if limit

    result = if adapter_class
               adapter_class.constantize.new(config).deliver(to: to, text: text)
             else
               Sms::Result.failure("SMS provider not configured: #{provider.inspect}")
             end

    report_failure(result) unless result.success?
    result
  end

  def self.provider
    config[:provider].presence || ("log" if Rails.env.development? || Rails.env.test?)
  end

  def self.config
    (Rails.application.secrets.sms || {}).to_h.with_indifferent_access
  end

  def self.daily_limit
    (config[:daily_limit].presence || DEFAULT_DAILY_LIMIT).to_i
  end

  def self.monthly_limit
    (config[:monthly_limit].presence || DEFAULT_MONTHLY_LIMIT).to_i
  end

  def self.refuse(limit)
    report_limit(limit) if SmsDeliveryCount.claim_limit_report
    Sms::Result.limit_reached(limit)
  end

  def self.report_limit(limit)
    instance = Rails.application.secrets.server_name.presence || Setting["url"]
    message = "SMS #{limit} limit reached on #{instance}"
    Rails.logger.warn("[SMS] #{message}")
    Sentry.capture_message(
      message,
      level: :warning,
      extra: { instance: instance, limit: limit, daily_limit: daily_limit, monthly_limit: monthly_limit }
    )
  end

  def self.report_failure(result)
    message = "SMS delivery via #{provider || "none"} failed: #{result.error}"
    Rails.logger.error("[SMS] #{message}")
    Sentry.capture_message(message, level: :error)
  end
end

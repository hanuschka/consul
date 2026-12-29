# Logs a failed platform call and reports it to Sentry. What leaves Consul is
# kept to what helps debugging: the platform's error code and message (cut
# at MESSAGE_MAX), never its details, which may repeat what someone typed,
# and the endpoint without its query, which may carry a search or a filter.
# Errors are grouped by the path with its ids replaced (path_template), so
# one broken endpoint is one Sentry issue, not one per survey or project.
module Mitmachbox::ErrorReporter
  module_function

  SILENCED_STATUSES = [404, 409, 422].freeze
  MESSAGE_MAX = 500
  ID_SEGMENT = /\A(\d+|\h{8}-\h{4}-\h{4}-\h{4}-\h{12})\z/

  def report_error(response, context:)
    endpoint = endpoint_of(response)

    Rails.logger.error(
      "[Mitmachbox] API error: #{response.code} for #{endpoint} (context: #{context})"
    )

    return if SILENCED_STATUSES.include?(response.code.to_i)
    return unless sentry_enabled?

    Sentry.capture_message(
      "Mitmachbox API Error",
      level: :error,
      fingerprint: ["mitmachbox-api-error", path_template(context)],
      extra: {
        status_code: response.code,
        **body_summary(response.body),
        endpoint:,
        context:
      }
    )
  end

  def report_exception(exception, context:)
    Rails.logger.error(
      "[Mitmachbox] Connection error: #{exception.class} for #{context}"
    )

    return unless sentry_enabled?

    Sentry.capture_exception(
      exception,
      fingerprint: ["mitmachbox-api-error", path_template(context)],
      extra: {
        endpoint: context,
        error_type: "connection_error"
      }
    )
  end

  # The path with every number and UUID segment as ":id".
  def path_template(path)
    path.to_s.split("/", -1).map { |segment| ID_SEGMENT.match?(segment) ? ":id" : segment }.join("/")
  end

  def endpoint_of(response)
    uri = response.request&.uri
    return "" if uri.nil?

    uri = URI(uri.to_s)
    uri.query = nil
    uri.to_s
  rescue URI::InvalidURIError
    ""
  end

  # The platform's error envelope { code, message, details } without details;
  # an answer that is no such JSON (a proxy's HTML page) only by its size.
  def body_summary(body)
    parsed = JSON.parse(body.to_s)
    raise JSON::ParserError unless parsed.is_a?(Hash)

    { response_code: parsed["code"].to_s.first(MESSAGE_MAX),
      response_message: parsed["message"].to_s.first(MESSAGE_MAX) }
  rescue JSON::ParserError
    { response_bytes: body.to_s.bytesize }
  end

  def sentry_enabled?
    Mitmachbox.config[:report_errors_to_sentry].present?
  end
end

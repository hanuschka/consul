# The filter of the results tab, read from the URL: channel ("Antworten von"),
# language, basis ("Stimmen") and the timeline's view and day. Every value is
# checked; anything not accepted becomes blank, so a stale or hand-made URL
# never reaches the platform as a 400.
#
# Channel values in Consul URLs: nil = all, "web", "loc:<place>" ("loc:" alone
# = boxes without a place).
class Mitmachbox::ResultsFilter
  BASES = %w[all confirmed].freeze
  VIEWS = %w[daily hourly].freeze
  # German and SurveyVersion::LANGUAGES on the platform: the only languages
  # its results and open answers accept as a filter (anything else is a 400).
  LANGUAGES = %w[de ls en tr uk ru pl ro hr sq bg it fr es nl cs].freeze
  ISO_DAY = /\A\d{4}-\d{2}-\d{2}\z/

  attr_reader :channel, :language, :basis, :view, :day

  # params: ActionController::Parameters or a Hash.
  def self.from_params(params)
    params = params.to_unsafe_h if params.respond_to?(:to_unsafe_h)
    values = params.to_h.with_indifferent_access
    new(channel: values[:channel], language: values[:language], basis: values[:basis],
        view: values[:view], day: values[:day])
  end

  # The channel value of an entry of results["channels"].
  def self.channel_value(channel)
    channel["source"] == "web" ? "web" : "loc:#{channel['location']}"
  end

  def initialize(channel: nil, language: nil, basis: nil, view: nil, day: nil)
    @channel = clean_channel(channel)
    @language = clean_language(language)
    @basis = clean_choice(basis, BASES)
    @view = clean_choice(view, VIEWS) || "daily"
    @day = clean_day(day)
  end

  # Query for the platform's results endpoint, without nil values.
  def api_query
    open_answers_query.merge(basis: basis).compact
  end

  # Query for the platform's open answers endpoint (no basis there).
  def open_answers_query
    { source: source, location: location, language: language }.compact
  end

  # True when the figures are narrowed down (view and day do not count).
  def active?
    channel.present? || language.present? || basis.present?
  end

  # The non-blank URL parameters; the default view is left out.
  def to_h
    { channel: channel, language: language, basis: basis,
      view: (view unless view == "daily"), day: day&.iso8601 }.compact
  end

  # A new filter with the overrides applied (and checked like URL parameters).
  def merge(overrides)
    self.class.new(**{ channel: channel, language: language, basis: basis, view: view, day: day }.merge(overrides))
  end

  private

  def source
    return nil if channel.blank?

    channel == "web" ? "web" : "device"
  end

  def location
    channel.delete_prefix("loc:") if channel&.start_with?("loc:")
  end

  def clean_channel(value)
    value if value.is_a?(String) && (value == "web" || value.start_with?("loc:"))
  end

  def clean_language(value)
    value if LANGUAGES.include?(value)
  end

  def clean_choice(value, allowed)
    value if allowed.include?(value)
  end

  def clean_day(value)
    return value if value.is_a?(Date)
    return nil unless value.is_a?(String) && value.match?(ISO_DAY)

    Date.iso8601(value)
  rescue Date::Error
    nil
  end
end

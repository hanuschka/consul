# The number check of the AI texts of the tab „Presse & Veröffentlichung“:
# every number the model writes must come from the facts the server built, or
# be a whole percentage of two of them. Ported from the platform's NumberCheck.
#
#   Press::NumberCheck.new(facts).unbacked("1.240 Menschen, 81 %") # => ["81 %"]
#
# Fact numbers: every Numeric leaf of the facts plus every number written in a
# String leaf or a hash key (a title „Linie 7“ backs a „7“). A date in the
# text ("12.10.2026", "2.11.2026") that a fact string holds, as digits or in
# words ("12. Oktober bis 2. November 2026"), is removed from the text before
# the check, so its parts are not read as numbers. Web addresses hold
# no figures: they are left out on both sides, so the digits of a link neither
# back a number nor count as one.
#
# A number is backed when it is
#   - an integer of at most 1 (not a percentage),
#   - the percentage 0 or 100,
#   - a fact number (decimals compared at one decimal place),
#   - or a percentage p with two integer facts 0 < a <= b and
#     (100.0 * a / b).round == p.
class Press::NumberCheck
  # "1.240" (thousands separator: a dot, or a no-break space U+00A0 / U+202F)
  # or "98" or "3,5" or "1.240,50". A comma continues a number only when a
  # digit follows ("1.240, davon 412" is 1.240 and 412).
  TOKEN = /(?<!\d)(?<!\d[.,])\d{1,3}(?:[.\u00A0\u202F]\d{3})+(?:,\d+)?(?!\d)|\d+(?:,\d+)?/
  # A space, no-break space (U+00A0) or narrow no-break space (U+202F) may
  # stand before the sign.
  PERCENT_SUFFIX = /\A(?:[   ]?%|[   ]Prozent\b)/
  DATE = /(?<!\d)\d{1,2}\.\d{1,2}\.\d{4}(?!\d)/
  MONTHS = %w[Januar Februar März April Mai Juni Juli August September Oktober November Dezember].freeze
  MONTH = "(#{MONTHS.join('|')})".freeze
  # "2. November 2026"
  WORD_DATE = /(?<!\d)(\d{1,2})\.\s#{MONTH}\s(\d{4})(?!\d)/
  # "12. bis 30. November 2026", "12. Oktober bis 2. November 2026": the start
  # takes the month and year it leaves out from the end.
  WORD_PERIOD = /(?<!\d)(\d{1,2})\.(?:\s#{MONTH})?(?:\s(\d{4}))?\sbis\s(\d{1,2})\.\s#{MONTH}\s(\d{4})(?!\d)/
  URL = %r{(?:\bhttps?://|\bwww\.)\S+}i
  # A web address without a scheme ("stadt.de/p/ab77"): its digits are no figures either.
  BARE_DOMAIN = %r{\b[a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:de|com|org|net|eu|today|info|bayern|city)\b(?:/\S*)?}i

  def initialize(facts)
    @strings = []
    @numbers = []
    collect(facts)
    @strings.each { |string| @numbers.concat(self.class.numbers_in(self.class.without_links(string))) }
    @known = @numbers.to_set { |number| number.to_f.round(1) }
    @dates = @strings.flat_map { |string| self.class.dates_in(string) }.to_set
  end

  # The numbers in `text` the facts do not back, as written ("81 %", "3,5"),
  # each once, in order of appearance.
  def unbacked(text)
    text = self.class.without_links(text)
    text = text.gsub(DATE) { |date| @dates.include?(self.class.digit_date(date)) ? " " : date }
    found = []
    text.scan(TOKEN) do
      match = Regexp.last_match
      suffix = text[match.end(0)..][PERCENT_SUFFIX]
      written = suffix ? "#{match[0]}#{suffix}" : match[0]
      found << written unless backed?(self.class.parse(match[0]), percent: !suffix.nil?)
    end
    found.uniq
  end

  # `string` without its web addresses (with or without scheme).
  def self.without_links(string)
    string.to_s.gsub(URL, " ").gsub(BARE_DOMAIN, " ")
  end

  # The dates `string` holds, as [day, month, year], written as digits or in words.
  def self.dates_in(string)
    digits = string.scan(DATE).map { |date| digit_date(date) }
    words = string.scan(WORD_DATE).map { |day, month, year| word_date(day, month, year) }
    periods = string.scan(WORD_PERIOD).flat_map do |day, month, year, end_day, end_month, end_year|
      [word_date(day, month || end_month, year || end_year), word_date(end_day, end_month, end_year)]
    end
    digits + words + periods
  end

  # "02.11.2026" -> [2, 11, 2026]
  def self.digit_date(date)
    date.split(".").map(&:to_i)
  end

  def self.word_date(day, month, year)
    [day.to_i, MONTHS.index(month) + 1, year.to_i]
  end

  # Every number written in `string`, parsed.
  def self.numbers_in(string)
    string.to_s.scan(TOKEN).map { |token| parse(token) }
  end

  # "1.240" -> 1240, "3,5" -> 3.5, "1.240,5" -> 1240.5, "98" -> 98.
  def self.parse(token)
    plain = token.delete(".\u00A0\u202F")
    return plain.tr(",", ".").to_f if plain.include?(",")

    plain.to_i
  end

  private

    def backed?(value, percent:)
      return true if !percent && value.is_a?(Integer) && value <= 1
      return true if percent && [0, 100].include?(value)
      return true if @known.include?(value.to_f.round(1))

      percent && value.is_a?(Integer) && derived_percents.include?(value)
    end

    # Every whole percentage two integer facts give (part <= whole).
    def derived_percents
      @derived_percents ||= begin
        integers = @numbers.select { |number| number.is_a?(Integer) && number.positive? }.uniq.sort
        percents = Set.new
        integers.each_with_index do |whole, index|
          integers[0..index].each { |part| percents << (100.0 * part / whole).round }
        end
        percents
      end
    end

    def collect(node)
      case node
      when Hash
        node.each do |key, value|
          @strings << key.to_s
          collect(value)
        end
      when Array then node.each { |value| collect(value) }
      when String then @strings << node
      when Numeric then @numbers << node
      end
    end
end

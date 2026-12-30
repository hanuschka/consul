# The texts of citizens' contributions as one AI call gets them: without markup
# and whole. Only when all of them together exceed max_total are the longest
# ones shortened, to the one length at which everything fits.
class AiAnalytics::ContributionTexts
  MAX_TOTAL = 200_000

  attr_reader :limit

  def self.plain(value)
    Loofah.fragment(value.to_s).scrub!(:prune).to_text(encode_special_chars: false).squish
  end

  def initialize(values, max_total: MAX_TOTAL)
    @plain_texts = Hash.new { |texts, value| texts[value] = self.class.plain(value) }
    @lengths = values.map { @plain_texts[it].length }
    @limit = fitting_limit(max_total)
  end

  # The text to send for one of the values given to new.
  def [](value)
    text = @plain_texts[value]

    limit ? text.truncate(limit) : text
  end

  def shortened_count
    limit ? @lengths.count { it > limit } : 0
  end

  # How many texts were shortened to how many characters, nil when none was.
  def shortening
    { count: shortened_count, limit: limit } if limit
  end

  private

    # Walks from the shortest text to the longest. Each one may use an equal
    # share of what is left; the first that needs more sets the limit for itself
    # and all longer ones. Nil when every text fits whole.
    def fitting_limit(max_total)
      remaining = max_total
      sorted = @lengths.sort

      sorted.each_with_index do |length, index|
        share = remaining / (sorted.size - index)
        return [share, 1].max if length > share

        remaining -= length
      end

      nil
    end
end

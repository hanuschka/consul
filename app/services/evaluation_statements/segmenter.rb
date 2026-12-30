# Cuts a cleaned text into numbered sentences. The model answers with these
# numbers only, so a passage is always the citizen's own words at a known
# position. For every segment text[start_pos...end_pos] == segment.text.
#
# When in doubt it does not cut: two sentences in one segment mark a little too
# much, half a sentence marks something nobody said.
class EvaluationStatements::Segmenter < ApplicationService
  MAX_LENGTH = 400
  # A comma earlier than this would leave a scrap in front of it.
  MIN_CLAUSE = 80

  Segment = Data.define(:number, :start_pos, :end_pos, :text)

  BULLET = /\A[[:space:]]*(?:[-–—•*·▪◦‣][[:space:]]+)+/
  SENTENCE_END = /[.!?…]+["'“”«»)\]]*(?=[[:space:]])/

  # Words that end in a full stop inside a sentence. "usw." and "etc." are left
  # out: followed by a capital letter they mostly end one.
  ABBREVIATIONS = %w[
    abs abzgl allg bspw bzgl bzw ca dipl dr evtl exkl fam ggf hr inkl ing lt
    max min mind mio mrd nr prof sog st std str tel vgl zzgl
  ].to_set.freeze

  def initialize(text)
    @text = text
  end

  def call
    ranges = lines.flat_map { |from, to| sentences(from, to) }
      .flat_map { |from, to| pieces(from, to) }
      .select { |from, to| text[from...to].match?(/[\p{L}\p{N}]/) }

    ranges.each_with_index.map do |(from, to), index|
      Segment.new(number: index + 1, start_pos: from, end_pos: to, text: text[from...to])
    end
  end

  private

    attr_reader :text

    def lines
      text.to_enum(:scan, /[^\n]+/).map { [Regexp.last_match.begin(0), Regexp.last_match.end(0)] }
    end

    def sentences(from, to)
      line = text[from...to]
      start = line[BULLET].to_s.length
      ends = line.to_enum(:scan, SENTENCE_END).map { Regexp.last_match }
        .select { ends_sentence?(it) }
        .map { it.end(0) }

      (ends + [line.length]).uniq.filter_map do |stop|
        next if stop <= start

        range = trimmed(from + start, from + stop)
        start = stop
        range
      end
    end

    def ends_sentence?(match)
      return true if match[0].match?(/[!?]/)
      return false if match.post_match.lstrip.match?(/\A\p{Ll}/)

      !match[0].start_with?(".") || match[0].start_with?("..") || !abbreviation?(match.pre_match)
    end

    # The last word before a full stop: "z", "z.B", "ca", "Hauptstr", "12".
    def abbreviation?(before)
      word = before[/[\p{L}\p{N}.]+\z/].to_s.downcase

      word.match?(/\A(?:\p{L}|\p{N}{1,2}|(?:\p{L}{1,3}\.)+\p{L}{1,3})\z/) ||
        word.end_with?("str") || ABBREVIATIONS.include?(word)
    end

    def pieces(from, to)
      ranges = []

      while to - from > MAX_LENGTH
        cut = from + cut_length(text[from, MAX_LENGTH])
        ranges << trimmed(from, cut)
        from = cut
      end

      ranges << trimmed(from, to)
    end

    def cut_length(window)
      comma = window.rindex(/,[[:space:]]/)
      return comma + 1 if comma && comma >= MIN_CLAUSE

      window.rindex(/[[:space:]]/)&.nonzero? || whole_characters(window)
    end

    # Not in the middle of an emoji that is made of several code points.
    def whole_characters(window)
      length = window.length - window.grapheme_clusters.last.length

      length.positive? ? length : window.length
    end

    def trimmed(from, to)
      part = text[from...to]

      [from + part[/\A[[:space:]]*/].length, to - part[/[[:space:]]*\z/].length]
    end
end

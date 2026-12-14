# What people wrote, as quotes over the full width (round 14): the newest first, the
# first three in view, the rest behind "Alle … zeigen" (App.PollResults). An entry is a
# hash with "text" and, where known, "author_name" and "created_at".
class Polls::ResultQuotesComponent < ApplicationComponent
  SHOWN = 3
  attr_reader :more_key

  def initialize(entries:, more_key: "more")
    @entries = entries
    @more_key = more_key
  end

  def render?
    entries.any?
  end

  def entries
    @list ||= begin
      list = @entries.select { |entry| entry["text"].to_s.strip.present? }
      list.any? { |entry| entry["created_at"].present? } ? list.reverse : list
    end
  end

  # Who and when, as far as the poll shows it.
  def meta(entry)
    time = entry["created_at"].present? ? Time.zone.parse(entry["created_at"]) : nil

    [
      entry["author_name"].presence,
      (l(time, format: t("custom.polls.detail.figures.quote_time")) if time)
    ].compact.join(" · ")
  end

  def more_label
    t("custom.polls.detail.figures.#{more_key}", count: entries.size)
  end
end

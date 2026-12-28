# The statistics of a poll for citizens: how many took part and by which channel, and,
# where profiles carry it, by age, gender, area and the client's own groups. Each
# distribution as bars in the client's colour; what has no data is left out.
class Polls::StatsOverviewComponent < ApplicationComponent
  Section = Struct.new(:title, :rows, keyword_init: true)
  attr_reader :stats

  def initialize(stats:)
    @stats = stats
  end

  def total
    stats.total_participants
  end

  def channels
    @channels ||= stats.channels
  end

  def channel_count(channel)
    breakdown[channel][:participants].to_i
  end

  def channel_label(channel)
    t("polls.show.stats.#{channel == "letter" ? "mail" : channel}")
  end

  def blank_votes
    channels.sum { |channel| breakdown[channel][:white].to_i }
  end

  def null_votes
    channels.sum { |channel| breakdown[channel][:null_votes].to_i }
  end

  def sections
    @sections ||= begin
      list = []
      [Stats::AgeStatsComponent, Stats::GenderStatsComponent, Stats::GeozoneStatsComponent].each do |klass|
        figures = klass.new(stats: stats)
        list << section(figures.title, figures.labels, figures.values) if figures.render?
      end
      stats.individual_group_breakdown.each do |group|
        list << section(group[:name], group[:values].map { |value| value[:name] }, group[:values].map { |value| value[:count] })
      end
      list.select { |entry| entry.rows.any? }
    end
  end

  private

    def breakdown
      @breakdown ||= stats.channel_breakdown
    end

    def section(title, labels, values)
      pairs = labels.zip(values.map(&:to_i)).reject { |_, count| count.zero? }
      sum = pairs.sum { |_, count| count }
      top = pairs.map(&:last).max
      # Where every group is the same size none is marked as the largest.
      level = pairs.size > 1 && pairs.all? { |_, count| count == top }
      rows = pairs.map do |label, count|
        { label: label, count: count, share: (count * 100.0 / sum).round, lead: count == top && !level }
      end
      Section.new(title: title, rows: rows)
    end
end

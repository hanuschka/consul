# frozen_string_literal: true

# One topic of a working group as a row of the list (decided 09.12.2026,
# galerie/arbeitskreise): its title, below who brought it in and when, at the end how many
# comments it has. The whole row leads to the topic.
#
# The administration also sees topics that were hidden; their row says so.
class Topics::RowComponent < ApplicationComponent
  attr_reader :topic

  def initialize(topic:)
    @topic = topic
  end

  def url
    community_topic_path(topic.community_id, topic)
  end

  # "Anna Beispiel · 06.12.2026"
  def meta
    [
      topic.author_name,
      l(topic.created_at.to_date, format: :date_only),
      (t("custom.topics.row.hidden") if topic.hidden?)
    ].compact.join(" · ")
  end

  def comments_count
    topic.comments_count.to_i
  end

  def comments_text
    t("custom.topics.row.comments", count: comments_count)
  end
end

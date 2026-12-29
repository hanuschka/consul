# frozen_string_literal: true

# The head of the pages of a working group (Arbeitskreis): the way back, the heading, what
# the page is for (the block) and the slim row of the entry the group belongs to. It is the
# head of the dashboard an author has for an entry and uses its template; only the ways
# back differ.
#
# resource: the entry of the group, a proposal or a budget investment
# back:     :entry from the page of the group, :community from the form of a new topic,
#           :topic from the form that changes one (needs topic:)
# entry:    false leaves the row of the entry out, where the page sets it as the first card
#           of its main column
class Communities::HeadComponent < Proposals::DashboardHeadComponent
  WAYS_BACK = %i[entry community topic].freeze

  delegate :community_back_link_path, to: :helpers

  def initialize(community:, resource:, title:, back: :entry, topic: nil, entry: true)
    super(proposal: resource, title: title, entry: entry)
    @community = community
    @topic = topic
    @back = WAYS_BACK.include?(back) ? back : :entry
  end

  def back_url
    case @back
    when :community then community_path(@community)
    when :topic then community_topic_path(@community, @topic)
    else community_back_link_path(@community)
    end
  end

  def back_text
    t("custom.community.back_to_#{@back}")
  end
end

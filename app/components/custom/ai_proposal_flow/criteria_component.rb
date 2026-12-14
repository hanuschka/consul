# frozen_string_literal: true

# The criteria a phase sets for the entries of its AI flow, as two short lists: what has
# to be met before an entry can be handed in, and what goes into its score.
#
# heading: the level of the two group headings; they follow the heading of what holds them.
class AiProposalFlow::CriteriaComponent < ApplicationComponent
  HEADINGS = %i[h2 h3].freeze

  attr_reader :heading

  def initialize(criteria:, heading: :h3)
    @criteria = criteria.to_a
    @heading = HEADINGS.include?(heading) ? heading : :h3
  end

  def groups
    [[:hard, @criteria.select(&:hard?)], [:soft, @criteria.reject(&:hard?)]].reject { |_, list| list.empty? }
  end

  def render?
    @criteria.any?
  end
end

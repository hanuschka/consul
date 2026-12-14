# frozen_string_literal: true

# The line above a question that gives out a budget: "Noch 2 von 5 Punkten frei" with one
# dot per point where there are no more than ten. Above the options of a points question
# (Polls::Questions::RegularAnswersComponent) and above the map of a map question
# (Polls::Questions::MapPointsAnswersComponent, whose script poll_map_points.js redraws
# it the same way after each pin).
#
# texts: the scope of the keys budget_html and budget_full, e.g.
# "custom.polls.questions.points".
class Polls::PointsBudgetComponent < ApplicationComponent
  # Up to so many points the line shows them as dots.
  PIPS = 10

  attr_reader :max, :free, :texts, :html_class

  def initialize(max:, free:, texts:, html_class: nil)
    @max = max.to_i
    @free = [[free.to_i, 0].max, @max].min
    @texts = texts
    @html_class = html_class
  end

  def text
    free.zero? ? t("#{texts}.budget_full", max: max) : t("#{texts}.budget_html", free: free, max: max)
  end

  def pips?
    max.between?(1, PIPS)
  end

  def free_pip?(index)
    index >= max - free
  end
end

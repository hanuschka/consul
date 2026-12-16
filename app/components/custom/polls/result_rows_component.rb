# frozen_string_literal: true

# The rows of a result: per answer or group its name, its figure and a bar of its share,
# the largest one marked. On the results page under each question
# (Polls::ResultQuestionComponent) and in the window "Details" for the people who chose
# an answer (polls/questions/answers/details).
#
# rows: Row structs or hashes with the same keys. figure replaces the standard figure
# (share, then the count); action stands after the figure, e.g. the button "Details".
class Polls::ResultRowsComponent < ApplicationComponent
  Row = Struct.new(:label, :count, :share, :lead, :figure, :action, keyword_init: true)

  attr_reader :rows

  def initialize(rows:)
    @rows = rows.map { |row| row.is_a?(Hash) ? Row.new(**row) : row }
  end

  def figure(row)
    row.figure || safe_join([tag.strong(number_to_percentage(row.share, precision: 0)), " ",
                             tag.small("· #{number_with_delimiter(row.count)}")])
  end
end

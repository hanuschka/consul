class SimilarContributions::NoticeComponent < ApplicationComponent
  SURFACE = "notice".freeze

  attr_reader :matches

  def initialize(matches)
    @matches = Array(matches)
  end

  def render?
    matches.any?
  end
end

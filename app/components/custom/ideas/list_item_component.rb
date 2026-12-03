# frozen_string_literal: true

class Ideas::ListItemComponent < ApplicationComponent
  include Resources::PlaceOnCard

  attr_reader :idea

  def initialize(idea:)
    @idea = idea
  end

  def component_attributes
    {
      resource: idea,
      title: idea.title,
      description: idea.description,
      url: helpers.idea_path(idea)
    }
  end

  # The crop of the map an idea with a place shows where it has no photo.
  def map_image
    card_map_image(idea)
  end

  def map_marker
    card_marker_by_category(idea)
  end

  def days_left?
    idea.status == "active" && idea.remaining_days.to_i.positive?
  end
end

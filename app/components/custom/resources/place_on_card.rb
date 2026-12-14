# frozen_string_literal: true

# The place of an entry on its card. Where the entry has no photo, the card
# shows the crop of the map (MapLocations::CardImageService) with the marker the
# maps draw for it (MapLocation#get_feature_color, #get_feature_icon_name).
module Resources::PlaceOnCard
  def card_map_image(resource)
    image = resource.map_location&.card_image

    image if image&.attached?
  end

  # Proposals and budget investments: the colour of the sentiment, the symbol
  # of the one topic, the tags symbol for several.
  def card_marker_by_topics(resource)
    labels = resource.projekt_labels.to_a
    icon = labels.size == 1 ? labels.first.icon : ("tags" if labels.any?)

    { color: resource.sentiment&.color, icon: icon }
  end

  # Ideas and deficiency reports: colour and symbol of the category.
  def card_marker_by_category(resource)
    { color: resource.category&.color, icon: resource.category&.icon }
  end
end

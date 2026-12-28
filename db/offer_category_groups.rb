MachineTranslation.suppress do
  [
    { key: "offer_type", icon: "tag", required: true, de: "Angebotsart", en: "Offer type" },
    { key: "target_group", icon: "users", required: false, de: "Zielgruppe", en: "Target group" },
    { key: "costs", icon: "euro-sign", required: false, de: "Kosten", en: "Costs" },
    { key: "accessibility", icon: "universal-access", required: false,
      de: "Zugänglichkeit", en: "Accessibility" },
    { key: "social_area", icon: "map-marker-alt", required: true, de: "Sozialraum", en: "Social area" }
  ].each_with_index do |attributes, index|
    next if Offer::CategoryGroup.exists?(key: attributes[:key])

    group = Offer::CategoryGroup.new(key: attributes[:key], icon: attributes[:icon],
                                     required: attributes[:required], given_order: index + 1)
    %i[de en].each { |locale| Globalize.with_locale(locale) { group.name = attributes[locale] } }
    group.save!
  end
end

# frozen_string_literal: true

# Link from a system tile to the full list of its module ("Alle anzeigen"). On a landing page
# the link stays inside that page, and only while its navigation offers the list as well.
module ContentCard::MoreLink
  OVERVIEW_ROUTES = {
    "projekts" => :projekts_path,
    "polls" => :polls_path,
    "events" => :projekt_events_path
  }.freeze

  private

    def overview_url(preset, **params)
      if @custom_page.present?
        return unless helpers.navbar_item_preset_for_landing_page?(@custom_page, preset)

        helpers.public_send(:"landing_page_#{preset}_path", @custom_page.slug, **params)
      else
        helpers.public_send(OVERVIEW_ROUTES.fetch(preset), **params)
      end
    end
end

# frozen_string_literal: true

# The entries a system tile can show right now, in the order the tile shows them: the ones an
# admin has put in order by hand first, then everything else in the tile's own order. The
# tiles on the homepage and on landing pages read from here, and so does the list in /adm
# where the order is set, so both always agree on what qualifies.
class ContentCard::Items
  def initialize(content_card, custom_page: nil, user: nil)
    @content_card = content_card
    @custom_page = custom_page
    @user = user
  end

  def to_a
    @to_a ||= @content_card.in_item_order(candidates)
  end

  # Without a manual order the limit goes to the database, as it did before there was one.
  def first(limit)
    return candidates.first(limit) if @content_card.item_order.empty?

    to_a.first(limit)
  end

  private

    def candidates
      @candidates ||=
        case @content_card.kind
        when "active_projekts" then projekt_buckets.active
        when "current_projekts" then projekt_buckets.current
        when "expired_projekts" then projekt_buckets.expired
        when "events" then events
        when "current_polls" then polls
        else []
        end
    end

    def projekt_buckets
      ContentCard::ProjektBuckets.for(@custom_page, @user)
    end

    def events
      scope =
        if @custom_page.present?
          ProjektEvent
            .joins(:projekt_phase)
            .where(projekt_phases: {
              active: true,
              projekt_id: @custom_page.landing_projekts.activated.ids
            })
        else
          ProjektEvent.with_active_projekt
                      .with_phase_feature("general.show_on_home_page")
        end

      scope.includes(:projekt_phase, :translations).sort_by_incoming
    end

    def polls
      scope =
        if @custom_page.present?
          Poll
            .joins(:projekt_phase)
            .where(projekt_phases: {
              active: true,
              projekt_id: @custom_page.landing_projekts.ids
            })
        else
          Poll
        end

      scope
        .current
        .with_phase_feature("resource.show_on_home_page")
        .order(created_at: :asc)
    end
end

# frozen_string_literal: true

# Card "Aktivität" in the sidebar of the homepage: how much there is on the platform. A row
# with a list behind it is a link and shows an arrow; a mere number (comments) is plain text
# and stands apart below, so nobody has to guess what can be clicked.
class Sidebar::PlatformActivityComponent < ApplicationComponent
  delegate :current_user, to: :helpers

  Row = Struct.new(:label, :count, :url)

  def render?
    rows.any?
  end

  private

    def rows
      @rows ||= [
        Row.new(t("custom.general.resource_names.projekts"), projekts_count, helpers.projekts_path),
        Row.new(t("custom.general.resource_names.proposals"), proposals_count, helpers.proposals_path),
        Row.new(t("custom.general.resource_names.debates"), debates_count, helpers.debates_path),
        Row.new(t("custom.general.resource_names.polls"), polls_count, helpers.polls_path),
        Row.new(t("custom.general.resource_names.comments"), Comment.count, nil)
      ].select { |row| row.count.positive? }
    end

    def linked_rows
      rows.select(&:url)
    end

    def plain_rows
      rows.reject(&:url)
    end

    def projekts_count
      Projekt.visible_for(helpers.listing_user).index_order_all.count
    end

    def proposals_count
      Proposal.for_public_render.admin_accepted.meets_minimum_supports.count
    end

    def debates_count
      Debate.for_public_render.count
    end

    def polls_count
      scoped_projekt_ids = Projekt.visible_for(helpers.listing_user).show_in_sidebar_filter.select(:id)

      Poll.for_public_render.by_projekt_id(scoped_projekt_ids).count
    end

    def number(count)
      number_with_delimiter(count, delimiter: ".")
    end
end

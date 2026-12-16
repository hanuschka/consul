# frozen_string_literal: true

# One slim row that names an entry and leads to it: its picture, its title, when it was
# handed in. The head of a dashboard page shows it (Proposals::DashboardHeadComponent);
# the start page of the dashboard and the pages of a working group set it as the first
# card of their main column, so that the side column starts at the same height.
#
# The entry is a proposal or, for a working group, a budget investment.
class Proposals::DashboardEntryComponent < ApplicationComponent
  THUMB_SIZE = [144, 108].freeze

  attr_reader :resource

  delegate :show_image_thumbnail?, to: :helpers

  def initialize(resource)
    @resource = resource
  end

  def url
    investment? ? budget_investment_path(resource.budget_id, resource) : proposal_path(resource)
  end

  # The sign of the module, where the entry has no picture.
  def icon
    investment? ? "fas fa-euro-sign" : "fas fa-lightbulb"
  end

  # The picture of the entry, small. Without one the sign of the module stands in.
  def image_url
    return unless show_image_thumbnail?(resource)

    polymorphic_path(resource.image.attachment_variant(
      resize_to_fill: THUMB_SIZE,
      saver: { quality: 85 },
      format: "jpeg"
    ))
  rescue ArgumentError, URI::InvalidURIError, ActiveStorage::InvariableError
    nil
  end

  # "Eingereicht am 03.12.2026 · Stadtpark neu gestalten"
  def meta
    [date_text, resource.try(:projekt)&.name].compact_blank.join(" · ")
  end

  private

    def investment?
      resource.is_a?(Budget::Investment)
    end

    def draft?
      resource.respond_to?(:published?) && !resource.published?
    end

    def date_text
      return t("custom.proposals.dashboard.entry.draft") if draft?

      submitted_at = resource.try(:published_at) || resource.created_at

      t("custom.proposals.dashboard.entry.submitted", date: l(submitted_at.to_date, format: :date_only))
    end
end

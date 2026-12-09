# frozen_string_literal: true

# One slim row that names the entry a dashboard belongs to and leads to it: its picture,
# its title, when it was handed in. The head of a dashboard page shows it
# (Proposals::DashboardHeadComponent); the start page sets it as the first card of its
# main column, so that the side column starts at the same height.
class Proposals::DashboardEntryComponent < ApplicationComponent
  THUMB_SIZE = [144, 108].freeze

  attr_reader :proposal

  delegate :show_image_thumbnail?, to: :helpers

  def initialize(proposal)
    @proposal = proposal
  end

  # The picture of the entry, small. Without one the sign of the module stands in.
  def image_url
    return unless show_image_thumbnail?(proposal)

    polymorphic_path(proposal.image.attachment_variant(
      resize_to_fill: THUMB_SIZE,
      saver: { quality: 85 },
      format: "jpeg"
    ))
  rescue ArgumentError, URI::InvalidURIError, ActiveStorage::InvariableError
    nil
  end

  # "Eingereicht am 03.12.2026 · Stadtpark neu gestalten"
  def meta
    [date_text, proposal.projekt&.name].compact_blank.join(" · ")
  end

  private

    def date_text
      return t("custom.proposals.dashboard.entry.draft") unless proposal.published?

      t("custom.proposals.dashboard.entry.submitted", date: l(proposal.published_at.to_date, format: :date_only))
    end
end

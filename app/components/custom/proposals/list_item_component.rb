# frozen_string_literal: true

class Proposals::ListItemComponent < ApplicationComponent
  include Resources::PlaceOnCard

  delegate :projekt_phase_feature?, to: :helpers
  attr_reader :proposal, :proposal_ids

  def initialize(proposal:, voted: nil, proposal_ids: nil)
    @proposal = proposal
    @voted = voted
    @proposal_ids = proposal_ids
  end

  def component_attributes
    {
      resource: @proposal,
      projekt: proposal.projekt,
      title: proposal.title,
      description: proposal.description,
      url: proposal_path
    }
  end

  # The sentiment stands in the header of the card, a card without one renders no header.
  # The detail page shows the same pill.
  def pills
    @pills ||= Resources::PillsComponent.new(resource: proposal)
  end

  # Where the phase offers it.
  def show_follow_icon?
    helpers.resource_follow_icon_visible?(proposal)
  end

  # The topics stand in the text of the card, the image stays free.
  def show_topics?
    proposal.labels_available? && proposal.projekt_labels.any?
  end

  def proposal_path
    helpers.proposal_path(proposal)
  end

  # The crop of the map a proposal with a place shows where it has no photo.
  def map_image
    card_map_image(proposal)
  end

  def map_marker
    card_marker_by_topics(proposal)
  end

  def date_formated
    return if proposal.published_at.nil?

    l(proposal.published_at, format: :date_only)
  end

  def image_visible?
    helpers.form_attached_image_visible?(proposal)
  end

  def cover_video_still_frame?
    return false if image_visible? && helpers.show_image_thumbnail?(proposal)

    cover_video = proposal.cover_video
    cover_video.present? && cover_video.playable? && cover_video.attachment.previewable?
  end
end

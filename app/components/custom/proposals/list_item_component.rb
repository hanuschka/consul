# frozen_string_literal: true

class Proposals::ListItemComponent < ApplicationComponent
  delegate :projekt_phase_feature?, to: :helpers
  attr_reader :proposal, :proposal_ids

  def initialize(proposal:, voted: nil, proposal_ids: nil)
    @proposal = proposal
    @sentiment = proposal.sentiment
    @voted = voted
    @proposal_ids = proposal_ids
  end

  def component_attributes
    {
      resource: @proposal,
      projekt: proposal.projekt,
      title: proposal.title,
      description: proposal.description,
      header_style: header_style,
      url: proposal_path
    }
  end

  def proposal_path
    helpers.proposal_path(proposal)
  end

  def date_formated
    return if proposal.published_at.nil?

    l(proposal.published_at, format: :date_only)
  end

  def header_style
    helpers.sentiment_color_style(@sentiment)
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

# frozen_string_literal: true

# The table of a list of proposals: Beitrag, Art, Thema, Eingereicht, Unterstützung and the
# button to support. On a phone: topic and date below the title, the support on the right.
class Proposals::TableComponent < Resources::List::TableComponent
  def initialize(proposals:, proposal_ids: nil, **options)
    super(resources: proposals, **options)
    @proposal_ids = proposal_ids || proposals.map(&:id)
  end

  def columns
    @columns ||= [
      column(:title, t("custom.list_views.columns.contribution"), order: "alphabet", direction: :ascending),
      (column(:kind, t("custom.list_views.columns.kind")) if any_sentiment?),
      column(:topic, t("custom.list_views.columns.topic"), phone: :meta),
      column(:submitted, t("custom.list_views.columns.submitted"), order: "created_at", phone: :meta),
      column(:support, t("custom.list_views.columns.support"), numeric: true, order: "votes_up",
                                                               phone: :value),
      column(:action)
    ].compact
  end

  def default_caption
    t("custom.list_views.captions.proposals")
  end

  def title(proposal)
    proposal.title
  end

  def url(proposal)
    helpers.proposal_path(proposal)
  end

  def cell_kind(proposal)
    pill_status(proposal)
  end

  def cell_topic(proposal)
    topics(proposal)
  end

  def cell_submitted(proposal)
    quiet(l(proposal.published_at, format: :date_only)) if proposal.published_at.present?
  end

  def live_columns
    [:support]
  end

  def cell_support(proposal)
    return unless votes?(proposal)

    if up_and_down?(proposal)
      rating(proposal.cached_votes_up, proposal.cached_votes_down)
    elsif quorum?(proposal)
      quorum(proposal.total_votes, proposal.custom_votes_needed_for_success)
    else
      helpers.number_with_delimiter(proposal.total_votes)
    end
  end

  # The support of the tile, made small; the answer of a support finds it by its id.
  def cell_action(proposal)
    return unless votes?(proposal) && voting_allowed?(proposal)

    tag.div(id: "#{dom_id(proposal)}_votes", class: "supports-container") do
      render Proposals::NewVotesComponent.new(proposal, show_share_popup: true, proposal_ids: @proposal_ids)
    end
  end

  private

    def any_sentiment?
      resources.any? { |proposal| proposal.try(:sentiment).present? }
    end

    def votes?(proposal)
      helpers.show_proposal_votes? &&
        (proposal.successful? || proposal.archived? || voting_allowed?(proposal))
    end

    def voting_allowed?(proposal)
      helpers.projekt_phase_feature?(proposal.projekt_phase, "resource.allow_voting")
    end

    def up_and_down?(proposal)
      helpers.projekt_phase_feature?(proposal.projekt_phase, "resource.enable_up_and_down_voting")
    end

    def quorum?(proposal)
      helpers.projekt_phase_feature?(proposal.projekt_phase, "resource.quorum_for_proposals")
    end
end

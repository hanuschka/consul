class ContentCard::LatestResourcesComponent < ApplicationComponent
  # The phase carries the projekt, whose page + translations the list item's
  # breadcrumbs render; the phase settings back projekt_phase_feature? checks.
  PHASE_ASSOCIATIONS = {
    projekt_phase: [:settings, { projekt: { page: :translations } }]
  }.freeze

  delegate :current_user, :current_ability, to: :helpers

  def initialize(content_card, custom_page: nil)
    @content_card = content_card
    @debates_limit = @content_card.settings["debates_limit"].to_i
    @proposals_limit = @content_card.settings["proposals_limit"].to_i
    @investments_limit = @content_card.settings["investments_limit"].to_i
    @deficiency_reports_limit = @content_card.settings["deficiency_reports_limit"].to_i
    @custom_page = custom_page
  end

  def render?
    latest_resources.any?
  end

  def voted_proposal_ids
    @voted_proposal_ids ||=
      Proposal.up_voted_ids_by(current_user, latest_resources.grep(Proposal))
  end

  private

    def landing_page_projekt_ids
      @custom_page.landing_projekts.activated.ids
    end

    def latest_resources
      @latest_resources ||= begin
        resources =
          (latest_debates + latest_proposals + latest_investment_proposals + latest_deficiency_reports)
          .sort_by(&:created_at).reverse

        preload_resource_associations(resources)

        resources
      end
    end

    # The author set is identical for all four resource types, so it is loaded
    # in one Preloader pass over the merged list instead of once per collection;
    # only the phase path differs per class.
    def preload_resource_associations(resources)
      preload_associations(resources, Resources::ListItem::AuthorComponent::PRELOAD_ASSOCIATIONS)
      preload_associations(
        resources.select { |resource| resource.is_a?(::Debate) || resource.is_a?(::Proposal) },
        PHASE_ASSOCIATIONS
      )
      preload_associations(resources.grep(::Budget::Investment), budget: PHASE_ASSOCIATIONS)
    end

    def preload_associations(records, associations)
      return if records.empty?

      ActiveRecord::Associations::Preloader.new(records: records, associations: associations).call
    end

    def latest_debates
      scoped_projekt_ids = Debate.scoped_projekt_ids_for_index(helpers.listing_user)

      if @custom_page&.landing?
        scoped_projekt_ids = scoped_projekt_ids & landing_page_projekt_ids
      end

      Debate.with_current_projekt
        .merge(Projekt.show_in_homepage)
        .by_projekt_id(scoped_projekt_ids)
        .sort_by_created_at.limit(@debates_limit)
    end

    def latest_proposals
      scoped_projekt_ids = Proposal.scoped_projekt_ids_for_index(helpers.listing_user)

      if @custom_page&.landing?
        scoped_projekt_ids = scoped_projekt_ids & landing_page_projekt_ids
      end

      Proposal
        .base_selection
        .with_current_projekt
        .meets_minimum_supports
        .merge(Projekt.show_in_homepage)
        .by_projekt_id(scoped_projekt_ids)
        .sort_by_created_at
        .limit(@proposals_limit)
    end

    def latest_investment_proposals
      investment_proposals =
        Budget::Investment
        .joins(budget: { projekt_phase: :projekt })
        .merge(Projekt.show_in_homepage)
        .merge(Projekt.visible_for(helpers.listing_user))
        .where.not(budgets: { projekt_phase_id: nil })

      if @custom_page&.landing?
        investment_proposals =
          investment_proposals
            .joins(budget: :projekt_phase)
            .where(projekt_phases: {
              active: true,
              projekt_id: landing_page_projekt_ids
            })
      end

      investment_proposals
        .sort_by_created_at
        .limit(@investments_limit)
    end

    def latest_deficiency_reports
      if @custom_page&.landing?
        return []
      end

      DeficiencyReport
        .accessible_by(helpers.listing_ability)
        .order(created_at: :desc)
        .limit(@deficiency_reports_limit)
    end
end

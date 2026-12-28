require "rails_helper"

describe ContentCard::LatestResourcesComponent, type: :component do
  # The AI flow saves its draft with admin_accepted left at the column default,
  # so publishing it is what has to hold it back for the admin.
  it "leaves out a published proposal of a moderated phase until an admin accepts it" do
    projekt = create(:projekt, show_in_homepage: true, show_in_sidebar_filter: true)
    projekt_phase = create(:proposal_phase, projekt: projekt, active: true)
    projekt_phase.settings
      .find_or_initialize_by(key: "feature.general.require_admin_acceptance")
      .update!(value: "active")
    draft = create(
      :proposal,
      projekt_phase: projekt_phase,
      title: "Shade for the playground",
      draft: true,
      published_at: nil
    )
    content_card =
      SiteCustomization::ContentCard
        .get_or_create_for_homepage
        .find { |card| card.kind == "latest_resources" }

    UserResources::PublishService.call(draft)
    render_inline(described_class.new(content_card))

    expect(page).not_to have_text("Shade for the playground")

    draft.update!(admin_accepted: true)
    render_inline(described_class.new(content_card))

    expect(page).to have_text("Shade for the playground")
  end
end

require "rails_helper"

describe Sidebar::ResourceAuthorComponent, type: :component do
  it "counts the proposals a visitor finds on the profile of the author" do
    author = create(:user)
    phase = create(:proposal_phase, active: true)
    # Every phase of a running portal carries the row, switched off unless asked for.
    phase.settings.find_or_create_by!(key: "feature.form.anonimize_authors").update!(value: "")
    accepted_proposal = create(:proposal, projekt_phase: phase, author: author)
    create(:proposal, projekt_phase: phase, author: author, admin_accepted: false)

    render_inline(Sidebar::ResourceAuthorComponent.new(resource: accepted_proposal))

    expect(page).to have_css(".sidebar-resource-author--resources a", text: /\b1\b/)
  end
end

require "rails_helper"

describe "Hidden fields of the comment form" do
  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
      phase.projekt.update!(activated: true)
      phase.settings.find_or_initialize_by(key: "feature.resource.show_comments").update!(value: "active")
    end
  end
  let(:proposal) { create(:proposal, projekt_phase: projekt_phase) }

  it "are not refilled by the browser after a reload" do
    sign_in create(:user)

    get proposal_path(proposal)

    form = Capybara.string(response.body).find("form#new_comment_proposal_#{proposal.id}")
    fields = %w[commentable_type commentable_id parent_id valuation].map do |name|
      form.find("input[name='comment[#{name}]']", visible: :all)
    end

    expect(fields.pluck(:autocomplete)).to all(eq "off")
    expect(fields.first.value).to eq "Proposal"
  end
end

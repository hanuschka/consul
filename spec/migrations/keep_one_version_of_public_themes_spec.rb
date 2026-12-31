require "rails_helper"
require Rails.root.join("db/migrate/20261231090000_keep_one_version_of_public_themes")

describe KeepOneVersionOfPublicThemes, :evaluation_statements do
  let(:phase) { create(:proposal_phase, active: true) }
  let(:theme) { phase.evaluation_themes.create!(title: "Schatten", approved_at: 1.minute.from_now) }

  before do
    allow(Ai::Settings).to receive_messages(feature_enabled?: true, ai_available?: true)
    Setting["ai.evaluation_statements"] = "active"
    read_proposal(phase, "Baum", theme: theme)
  end

  def both_on(projekt_phase = phase)
    projekt_phase.create_projekt_phase_evaluation_visibility!
                 .tap { it.update_columns(show_themes: true, show_topic_clustering: true) }
  end

  def migrate
    ActiveRecord::Migration.suppress_messages { described_class.new.up }
  end

  it "keeps the approved themes where visitors saw both" do
    visibility = both_on

    migrate

    expect(visibility.reload.themes_choice).to eq "approved"
  end

  it "keeps the automatic themes where visitors saw only these" do
    visibility = both_on
    theme.withdraw_approval!

    migrate

    expect(visibility.reload.themes_choice).to eq "automatic"
  end

  it "keeps the approved themes of a comment phase, which has no automatic ones" do
    visibility = both_on(create(:comment_phase))

    migrate

    expect(visibility.reload.themes_choice).to eq "approved"
  end

  it "leaves every other choice alone" do
    visibility = phase.create_projekt_phase_evaluation_visibility!(show_topic_clustering: true)

    expect { migrate }.not_to change { visibility.reload.attributes }
  end
end

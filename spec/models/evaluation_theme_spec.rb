require "rails_helper"

describe EvaluationTheme, :evaluation_statements do
  let(:phase) { create(:proposal_phase, active: true) }
  let(:user) { create(:administrator).user }

  def theme(title, **attributes)
    phase.evaluation_themes.create!(title: title, **attributes)
  end

  it "merges into another theme without losing what somebody wrote" do
    trees = theme("Bäume", summary: "Es fehlen Bäume.", response: "Wir pflanzen.", response_author: user)
    shade = theme("Schatten", summary: "Es ist heiß.", approved_at: 1.day.ago, approved_by: user)
    read_proposal(phase, "Bäume fehlen", theme: trees)
    read_proposal(phase, "Verworfen", theme: trees)
    statement("Verworfen").update!(dismissed_at: Time.current)

    trees.merge_into!(shade)

    expect(EvaluationTheme.sole).to have_attributes(
      title: "Schatten", summary: "Es ist heiß.\n\nEs fehlen Bäume.", response: "Wir pflanzen.",
      response_author: user, approved?: false, approved_by: nil, edited_at: be_present
    )
    expect(EvaluationStatement.distinct.pluck(:evaluation_theme_id)).to eq([shade.id])
  end

  it "keeps the approval and the answer when the account of their author is deleted" do
    approved = theme("Schatten", response: "Wir pflanzen.", response_author: user)
    approved.approve!(user)

    User.where(id: user.id).tap { Administrator.where(user_id: user.id).delete_all }.delete_all

    expect(approved.reload).to have_attributes(approved?: true, approved_by: nil, response: "Wir pflanzen.")
  end

  it "needs a title that fits" do
    expect(phase.evaluation_themes.build(title: " ")).not_to be_valid
    expect(phase.evaluation_themes.build(title: "a" * 121)).not_to be_valid
  end
end

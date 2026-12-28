require "rails_helper"

# A comment has no page of its own (Tobias 06.12.2026): /comments/:id, the address in mails,
# notifications and the list on a profile, leads to the page of its entry, at the comment.
describe "The address of a comment" do
  it "leads to the page of its entry, at the comment" do
    proposal = create(:proposal)
    comment = Comment.create!(commentable: proposal, user: create(:user), body: "Gute Idee.")

    get comment_path(comment)

    expect(response).to redirect_to("#{proposal_path(proposal)}#comment_#{comment.id}")
  end

  it "leads a comment on a passage to the text on its project page, the passage opened" do
    projekt = Projekt.create!(name: "Leitlinien", activated: true)
    phase = projekt.projekt_phases.create!(type: "ProjektPhase::LegislationPhase", active: true)
    draft_version = phase.reload.legislation_process.draft_versions.create!(
      title: "Entwurf", status: "published", body: "Die Stadt beteiligt ihre Bürgerinnen und Bürger."
    )
    passage = Legislation::Annotation.create!(draft_version: draft_version, author: create(:user), text: "Gut so.",
                                              quote: "beteiligt ihre Bürgerinnen",
                                              ranges: [{ "start" => "/p[1]", "startOffset" => 10,
                                                         "end" => "/p[1]", "endOffset" => 36 }])

    get comment_path(passage.comments.first)

    expect(response).to have_http_status(:redirect)
    expect(response.location).to include("/#{projekt.page.slug}?")
    expect(response.location).to include("projekt_phase_id=#{phase.id}")
    expect(response.location).to end_with("#annotation-id-#{passage.id}")
  end

  it "keeps the title of a proposal waiting for admin acceptance from other visitors" do
    proposal = create(:proposal, admin_accepted: false)
    comment = Comment.create!(commentable: proposal, user: proposal.author, body: "Gute Idee.")

    get comment_path(comment)

    expect(response).to redirect_to(proposals_path)
  end

  it "answers an unknown comment with not found" do
    expect { get comment_path(id: 0) }.to raise_error(ActiveRecord::RecordNotFound)
  end
end

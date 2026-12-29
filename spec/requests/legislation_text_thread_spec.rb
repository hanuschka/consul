require "rails_helper"

# The comments of a passage and the field for a new one, asked for by the text participation
# of a project page in the new design (header X-Dt-Text, App.DtLegislationText). The pages of
# the old design ask without the header and get the answers they always had.
describe "The comments of a passage in the text participation" do
  let(:projekt) { Projekt.create!(name: "Leitlinien", activated: true) }
  let(:phase) { projekt.projekt_phases.create!(type: "ProjektPhase::LegislationPhase", active: true) }
  let(:process) { phase.reload.legislation_process }
  let(:draft_version) do
    process.draft_versions.create!(title: "Entwurf", status: "published",
                                   body: "Die Stadt beteiligt ihre Bürgerinnen und Bürger frühzeitig.")
  end
  let(:passage) do
    Legislation::Annotation.create!(draft_version: draft_version, author: create(:user), text: "Gut so.",
                                    quote: "beteiligt ihre Bürgerinnen",
                                    ranges: [{ "start" => "/p[1]", "startOffset" => 10,
                                               "end" => "/p[1]", "endOffset" => 36 }])
  end
  let(:dt_header) { { "X-Dt-Text" => "1" } }

  around { |example| I18n.with_locale(:de) { example.run } }

  def comments_of(passage, headers: {})
    get legislation_process_draft_version_annotation_comments_path(process, draft_version, passage),
        xhr: true, headers: headers.merge("Accept" => "text/javascript")
    expect(response).to have_http_status(:ok)
    response.body
  end

  it "answers the new design with the passage and its comments in the comment look of the platform" do
    login_as(create(:user))
    comment = passage.comments.first

    body = comments_of(passage, headers: dt_header)

    expect(body).to include("App.DtLegislationText.showThread(")
    expect(body).to include("data-passage-id=\\\"#{passage.id}\\\"")
    expect(body).to include("dt-comments")
    expect(body).to include("comment_#{comment.id}_reply")
    expect(body).to include("js-add-comment-link")
    expect(body).not_to include("data-annotation-id=")
  end

  it "keeps the answer of the old design without the header" do
    body = comments_of(passage)

    expect(body).not_to include("App.DtLegislationText")
    expect(body).to include("#comments-box")
  end

  it "sorts the comments of the passage in place" do
    passage
    older = passage.comments.first
    newer = passage.comments.create!(body: "Später geschrieben", user: create(:user))

    get legislation_process_draft_version_annotation_comments_path(process, draft_version, passage, order: "newest"),
        xhr: true, headers: dt_header.merge("Accept" => "text/javascript")
    newest_first = response.body

    expect(newest_first.index("id=\\\"comment_#{newer.id}\\\"")).to be < newest_first.index("id=\\\"comment_#{older.id}\\\"")
    expect(newest_first).to include("order=oldest")
    expect(newest_first).to include(legislation_process_draft_version_annotation_comments_path(process, draft_version, passage))
  end

  it "asks visitors who are not signed in to sign in before they comment on a new passage" do
    get new_legislation_process_draft_version_annotation_path(process, draft_version),
        xhr: true, headers: dt_header.merge("Accept" => "text/javascript")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("App.DtLegislationText.showNewPassage(")
    expect(response.body).to include("dt-comment-gate")
    expect(response.body).not_to include("new_legislation_annotation")
  end

  it "gives who is signed in the field for a new passage" do
    login_as(create(:user, :verified))

    get new_legislation_process_draft_version_annotation_path(process, draft_version),
        xhr: true, headers: dt_header.merge("Accept" => "text/javascript")

    expect(response.body).to include("App.DtLegislationText.showNewPassage(")
    expect(response.body).to include("new_legislation_annotation")
    expect(response.body).to include("legislation_annotation_ranges")
  end
end

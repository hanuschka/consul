require "rails_helper"
require_relative "../../shared/api_client_helper"

describe "Comments API with deleted parents", type: :request do
  include ApiClientHelper

  let(:headers) { { "Authorization" => "Bearer #{create_api_client.access_token}" } }
  let!(:other_comment) { create(:comment, commentable: create(:proposal)) }

  def listed_comments
    get "/api/comments", params: { per_page: 50 }, headers: headers

    expect(response).to have_http_status(:ok)
    response.parsed_body.dig("data", "comments").index_by { |comment| comment["id"] }
  end

  it "lists a comment on an investment whose budget was deleted" do
    comment = create(:comment, commentable: create(:budget_investment))
    comment.commentable.budget.destroy!

    comments = listed_comments

    expect(comments.keys).to contain_exactly(comment.id, other_comment.id)
    expect(comments[comment.id]).not_to have_key("projekt_phase")
    expect(comments[other_comment.id]).to have_key("projekt_phase")
  end

  it "lists a comment on an annotation whose legislation process is hidden" do
    phase = create(:projekt_phase, type: "ProjektPhase::LegislationPhase")
    process = Legislation::Process.create!(title: "Draft statute", projekt_phase: phase)
    draft_version = process.draft_versions.create!(title: "Version 1", body: "The text", status: "published")
    annotation = Legislation::Annotation.create!(
      draft_version: draft_version,
      author: create(:user),
      text: "This sentence is unclear",
      quote: "The text",
      ranges: [{ "start" => "/p[1]", "startOffset" => 0, "end" => "/p[1]", "endOffset" => 8 }]
    )
    comment = annotation.comments.first
    process.hide

    comments = listed_comments

    expect(comments.keys).to contain_exactly(comment.id, other_comment.id)
    expect(comments[comment.id]).not_to have_key("projekt_phase")
    expect(comments[other_comment.id]).to have_key("projekt_phase")
  end
end

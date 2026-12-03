require "rails_helper"

describe "The comment block on the detail page of a proposal" do
  let(:author) { create(:user, username: "Anna Example") }
  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
      phase.projekt.update!(activated: true)
      phase.settings.find_or_initialize_by(key: "feature.resource.show_comments").update!(value: "active")
    end
  end
  let(:proposal) { create(:proposal, author: author, projekt_phase: projekt_phase) }

  def comment_block
    get proposal_path(proposal)

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body).find("#proposal-comments .dt-comments")
  end

  it "puts the comments on one sheet, replies below their comment" do
    comment = create(:comment, commentable: proposal, body: "A fountain children can reach")
    create(:comment, commentable: proposal, parent: comment, user: author, body: "Thank you")

    block = comment_block

    expect(block).to have_css(".dt-comments--sheet > .dt-comments--head h2.dt-comments--title " \
                              ".dt-comments--count.js-comments-count", exact_text: "2")
    expect(block).to have_css(".dt-comments--sheet > ul.comment-list > li > #comment_#{comment.id}.comment.dt-comment")
    expect(block).to have_css("#comment_#{comment.id} > .dt-comment--text", text: "A fountain children can reach")
    expect(block).to have_css("#comment_#{comment.id} > .dt-comment--who .dt-comment--date time",
                              text: I18n.l(comment.created_at, format: :date_only))
    expect(block).to have_css("#comment_#{comment.id} > ul.comment-list .dt-comment .dt-comment--badge.-author",
                              text: I18n.t("comments.comment.author"))
    expect(block).to have_css("#comment_#{comment.id}_reply .responses-count .collapse-children",
                              text: I18n.t("custom.shared.comment_sheet.replies_hide", count: 1))
    expect(block).to have_css("#comment_#{comment.id}_votes button.dt-comment-vote.-up")
    expect(block).not_to have_css(".comment-body")
    expect(block).not_to have_css(".dt-comments--empty")
  end

  it "invites visitors who are not signed in instead of warning them" do
    block = comment_block

    expect(block).to have_css(".dt-comments--write .dt-comment-gate",
                              text: I18n.t("custom.shared.comment_sheet.sign_in_hint"))
    expect(block).to have_link(I18n.t("custom.shared.comment_sheet.sign_in"),
                               class: "dt-comment-gate--button", href: /intended_path=/)
    expect(block).to have_link(I18n.t("custom.shared.comment_sheet.sign_up"))
    expect(block).to have_css(".dt-comments--empty", text: I18n.t("custom.shared.comment_sheet.empty"))
    expect(block).not_to have_css(".callout")
    expect(block).not_to have_css(".comment-form")
  end

  it "lets visitors who are not signed in reach for a reply and shows them the way in" do
    comment = create(:comment, commentable: proposal)

    block = comment_block
    row = block.find("#comment_#{comment.id}_reply")

    expect(row).to have_button(I18n.t("custom.shared.comment_sheet.reply"), class: "js-add-comment-link")
    expect(row).to have_css("#js-comment-form-comment_#{comment.id}.dt-comment-reply-gate", visible: :all)
    expect(row).to have_link(I18n.t("custom.shared.comment_sheet.reply_gate_sign_in"),
                             href: /intended_path=.*comment_#{comment.id}/, visible: :all)
    expect(row).to have_link(I18n.t("custom.shared.comment_sheet.reply_gate_sign_up"), visible: :all)
    expect(row).not_to have_css("textarea", visible: :all)
    expect(block).not_to have_css(".dt-comment.-bare")
  end

  it "puts the rating beside the text where nobody can reply any more" do
    comment = create(:comment, commentable: proposal)
    projekt_phase.update!(end_date: 1.day.ago, start_date: 3.days.ago)

    block = comment_block

    expect(block).to have_css("#comment_#{comment.id}.dt-comment.-bare #comment_#{comment.id}_votes")
    expect(block).not_to have_css(".js-add-comment-link")
    expect(block).not_to have_css(".dt-comment-reply-gate", visible: :all)
  end

  it "offers one writing line to who may comment" do
    login_as(create(:user))

    block = comment_block
    css_id = "proposal_#{proposal.id}"

    expect(block).to have_css(".dt-comments--write #js-comment-form-#{css_id}.comment-form.dt-comment-form " \
                              "textarea#comment-body-#{css_id}[rows='1'][name='comment[body]']")
    expect(block).to have_css("label.show-for-sr[for='comment-body-#{css_id}']")
    expect(block).to have_button(I18n.t("custom.shared.comment_sheet.submit"))
    expect(block).to have_button(I18n.t("custom.shared.comment_sheet.cancel"))
    expect(block).not_to have_css(".dt-comment-gate")
  end

  it "answers a reply and a rating in the look of the sheet" do
    login_as(create(:user))
    comment = create(:comment, commentable: proposal)

    post comments_path, xhr: true, params: {
      comment: { body: "Me too", commentable_type: "Proposal", commentable_id: proposal.id, parent_id: comment.id }
    }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("dt-comment--text")
    expect(response.body).to include(I18n.t("custom.shared.comment_sheet.replies_hide", count: 1))

    post vote_comment_path(comment, value: "yes"), xhr: true

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("dt-comment-vote -up -on")
  end

  it "shows a single comment on the sheet too" do
    comment = create(:comment, commentable: proposal)

    get comment_path(comment)

    expect(response).to have_http_status(:ok)
    expect(Capybara.string(response.body)).to have_css("main.comments .dt-comments--sheet #comment_#{comment.id}.dt-comment")
  end

  it "leaves the comments of the other modules as they are" do
    comment = create(:comment, commentable: create(:budget_investment))

    get comment_path(comment)

    expect(response).to have_http_status(:ok)

    page = Capybara.string(response.body)

    expect(page).to have_css("main.comments #comment_#{comment.id}.comment > .comment-body .reply .comment-votes .votes")
    expect(page).not_to have_css(".dt-comment")
    expect(page).not_to have_css(".dt-comments--sheet")
  end

  it "keeps a line for screen readers that says a new comment is on the page" do
    published = I18n.t("custom.shared.comment_sheet.published")

    expect(comment_block).to have_css(".js-comment-sheet-status[role='status'][data-published='#{published}']",
                                      visible: :all)
  end
end

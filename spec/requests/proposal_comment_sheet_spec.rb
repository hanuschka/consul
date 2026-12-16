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
    expect(block).to have_css("#comment_#{comment.id} > .dt-comment--who time.dt-comment--date",
                              text: I18n.l(comment.created_at, format: :date_only))
    expect(block).not_to have_css("#comment_#{comment.id} > .dt-comment--who a.dt-comment--date")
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

  describe "where nobody can reply any more" do
    let!(:comment) { create(:comment, commentable: proposal, body: "A fountain children can reach") }

    before { projekt_phase.update!(end_date: 1.day.ago, start_date: 3.days.ago) }

    def tools
      comment_block.find("#comment_#{comment.id}_reply > .dt-comment--tools")
    end

    it "still lets citizens report a comment" do
      login_as(create(:user))

      row = tools

      expect(row).to have_css("#comment_#{comment.id}_votes + .js-flag-actions " \
                              "a[href='#{flag_comment_path(comment)}']", visible: :all)
      expect(row).not_to have_css(".dt-comment-moderation", visible: :all)
      expect(row).not_to have_css(".delete-comment")
    end

    it "still lets who wrote a comment remove it" do
      login_as(comment.user)

      expect(tools).to have_css("form[action='#{hide_comment_path(comment)}'] button.delete-comment")
    end

    # Admins and project managers may still comment after the end, moderators may not.
    it "still offers moderation to moderators" do
      login_as(create(:moderator).user)

      row = tools

      expect(row).to have_css(".dt-comment-moderation #comment-moderation-#{comment.id} " \
                              "a[href='#{hide_moderation_comment_path(comment)}']", visible: :all)
      expect(row).to have_css("#comment-moderation-#{comment.id} " \
                              "a[href='#{hide_moderation_user_path(comment.user_id)}']", visible: :all)
    end

    it "offers no reply and shows visitors who are not signed in only the rating" do
      row = tools

      expect(row).to have_css("#comment_#{comment.id}_votes")
      expect(row).not_to have_css(".js-flag-actions a, .dt-comment-moderation, .delete-comment", visible: :all)
      expect(comment_block).not_to have_css(".js-add-comment-link")
    end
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

  it "keeps moderation in a menu at the end of the row instead of words beside the rating" do
    login_as(create(:administrator).user)
    comment = create(:comment, commentable: proposal, body: "A fountain children can reach")

    tools = comment_block.find("#comment_#{comment.id}_reply > .dt-comment--tools")

    expect(tools).to have_css("#comment_#{comment.id}_votes + .js-flag-actions + .dt-comment-moderation")
    expect(tools).to have_css(".dt-comment-moderation.js-studio-hide-on-preview #comment-moderation-#{comment.id} " \
                              "a[href='#{hide_moderation_comment_path(comment)}']", visible: :all)
    expect(tools).to have_css("#comment-moderation-#{comment.id} " \
                              "a[href='#{hide_moderation_user_path(comment.user_id)}']", visible: :all)
    expect(tools).not_to have_css("> .js-moderation-actions > a", visible: :all)
    expect(tools).not_to have_css(".divider", visible: :all)
  end

  it "hides a comment from the menu and keeps its replies on the sheet" do
    login_as(create(:administrator).user)
    comment = create(:comment, commentable: proposal, body: "Something that has to go")
    reply = create(:comment, commentable: proposal, parent: comment, body: "A reply that stays")

    put hide_moderation_comment_path(comment), xhr: true

    expect(response).to have_http_status(:ok)
    expect(comment.reload).to be_hidden
    expect(response.body).to include("#comment_#{comment.id}\").replaceWith(")
    expect(response.body).not_to include("Something that has to go")
    expect(response.body).to include("A reply that stays")
    expect(response.body).to include(I18n.t("comments.comment.deleted"))
    expect(response.body).to include("comment-moderation-#{reply.id}")
  end

  it "has no page for a single comment, its address leads to the comment on the proposal" do
    comment = create(:comment, commentable: proposal)

    get comment_path(comment)

    expect(response).to redirect_to("#{proposal_path(proposal)}#comment_#{comment.id}")
  end

  it "keeps a line for screen readers that says a new comment is on the page" do
    published = I18n.t("custom.shared.comment_sheet.published")

    expect(comment_block).to have_css(".js-comment-sheet-status[role='status'][data-published='#{published}']",
                                      visible: :all)
  end
end

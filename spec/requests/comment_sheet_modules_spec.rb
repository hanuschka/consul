require "rails_helper"

# Every module shows its comments through Shared::NewCommentsComponent. So every module
# shows them on the sheet of the redesigned detail pages, the way a proposal does
# (spec/requests/proposal_comment_sheet_spec.rb).
describe "The comment block of the other modules" do
  let(:reply) { I18n.t("custom.shared.comment_sheet.reply") }

  def comment_block(path, within)
    get path

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body).find("#{within} .dt-comments".strip)
  end

  shared_examples "the comment sheet" do
    it "puts the comments on the sheet and shows visitors who are not signed in the way in" do
      comment = create(:comment, commentable: commentable, body: "A fountain children can reach")

      block = comment_block(path, within)
      row = block.find("#comment_#{comment.id}_reply")

      expect(block).to have_css(".dt-comments--sheet ul.comment-list > li > #comment_#{comment.id}.comment.dt-comment " \
                                "> .dt-comment--text", text: "A fountain children can reach")
      expect(block).to have_css("#comment_#{comment.id}_votes button.dt-comment-vote.-up")
      expect(block).to have_css(".dt-comments--write .dt-comment-gate",
                                text: I18n.t("custom.shared.comment_sheet.sign_in_hint"))
      expect(block).to have_link(I18n.t("custom.shared.comment_sheet.sign_in"),
                                 class: "dt-comment-gate--button", href: /intended_path=#{return_path}/)
      expect(row).to have_button(reply, class: "js-add-comment-link")
      expect(row).to have_css("#js-comment-form-comment_#{comment.id}.dt-comment-reply-gate", visible: :all)
      expect(row).to have_link(I18n.t("custom.shared.comment_sheet.reply_gate_sign_in"),
                               href: /intended_path=.*comment_#{comment.id}/, visible: :all)
      expect(row).not_to have_css("textarea", visible: :all)
      expect(block).not_to have_css(".comment-body")
      expect(block).not_to have_css(".callout")
    end

    it "offers the writing line and a reply to who is signed in" do
      login_as(create(:user))
      comment = create(:comment, commentable: commentable)

      block = comment_block(path, within)
      row = block.find("#comment_#{comment.id}_reply")

      expect(block).to have_css(".dt-comments--write .comment-form.dt-comment-form " \
                                "textarea[rows='1'][name='comment[body]']")
      expect(block).to have_button(submit)
      expect(row).to have_button(reply, class: "js-add-comment-link")
      expect(row).to have_css("#js-comment-form-comment_#{comment.id}.dt-comment-form.-reply textarea", visible: :all)
      expect(block).not_to have_css(".dt-comment-gate")
      expect(block).not_to have_css(".dt-comment-reply-gate", visible: :all)
    end
  end

  describe "of an idea" do
    let(:commentable) { create(:idea, :accepted) }
    let(:path) { idea_path(commentable) }
    let(:within) { "" }
    let(:return_path) { CGI.escape(CGI.escape(idea_path(commentable))) }
    let(:submit) { I18n.t("custom.shared.comment_sheet.submit") }

    before do
      Setting["process.ideas"] = true
      Setting["ideas.enable_comments"] = true
    end

    it_behaves_like "the comment sheet"

    it "lets who wrote a comment remove it" do
      user = create(:user)
      login_as(user)
      comment = create(:comment, commentable: commentable, user: user)

      block = comment_block(path, within)

      expect(block).to have_css("#comment_#{comment.id}_reply .dt-comment--tools " \
                                "form[action='#{hide_comment_path(comment)}'] button.delete-comment")
    end
  end

  describe "of a deficiency report" do
    let(:commentable) { create(:deficiency_report, admin_accepted: true) }
    let(:path) { deficiency_report_path(commentable) }
    let(:within) { "" }
    let(:return_path) { CGI.escape(CGI.escape(deficiency_report_path(commentable))) }
    let(:submit) { I18n.t("custom.shared.comment_sheet.submit") }

    before do
      Setting["process.deficiency_reports"] = true
      Setting["deficiency_reports.enable_comments"] = true
    end

    it_behaves_like "the comment sheet"
  end

  describe "of a budget investment" do
    let(:commentable) { create(:budget_investment, feasibility: "feasible") }
    let(:budget) { commentable.budget }
    let(:path) { budget_investment_path(budget, commentable) }
    let(:within) { "#investment-comments" }
    let(:return_path) { CGI.escape(CGI.escape(budget_investment_path(budget, commentable))) }
    let(:submit) { I18n.t("custom.shared.comment_sheet.submit") }

    before do
      Setting["process.budgets"] = true
      budget.phases.update_all(enabled: true, starts_at: 2.months.from_now, ends_at: 3.months.from_now)
      budget.phases.where(kind: %w[informing accepting reviewing])
            .update_all(starts_at: 2.months.ago, ends_at: 1.month.ago)
      budget.phases.find_by(kind: "selecting").update_columns(starts_at: 1.day.ago, ends_at: 1.month.from_now)
      budget.update_columns(phase: "selecting")
      commentable.projekt_phase.settings.find_or_initialize_by(key: "feature.resource.show_comments")
                 .update!(value: "active")
    end

    it_behaves_like "the comment sheet"

    it "shows a single comment on the sheet too" do
      comment = create(:comment, commentable: commentable)

      get comment_path(comment)

      expect(response).to have_http_status(:ok)

      page = Capybara.string(response.body)

      expect(page).to have_css("main.comments .dt-comments--sheet #comment_#{comment.id}.dt-comment")
      expect(page).not_to have_css(".comment-body")
    end
  end

  describe "of a comment phase on the page of a project" do
    let(:projekt) { create(:projekt) }
    let(:commentable) do
      create(:comment_phase, projekt: projekt, active: true, start_date: 1.day.ago, end_date: 1.day.from_now)
    end
    let(:path) { page_path(projekt.page.slug, projekt_phase_id: commentable.id) }
    let(:within) { ".projekt-footer--inner" }
    let(:return_path) { CGI.escape(CGI.escape("/#{projekt.page.slug}?projekt_phase_id=#{commentable.id}")) }
    let(:submit) { I18n.t("custom.shared.comment_sheet.submit") }

    it_behaves_like "the comment sheet"
  end

  describe "below the list of projects" do
    let(:commentable) do
      Projekt.unscoped.find_by(special: true, special_name: "projekt_overview_page") ||
        create(:projekt, special: true, special_name: "projekt_overview_page")
    end
    let(:path) { projekts_path }
    let(:within) { "#projekt_comments" }
    let(:return_path) { CGI.escape(CGI.escape(projekts_path)) }
    let(:submit) { I18n.t("custom.shared.comment_sheet.submit") }

    before { Setting["process.projekts"] = true }

    it_behaves_like "the comment sheet"
  end
end

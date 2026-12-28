require "rails_helper"

describe Comments::SheetActionsComponent, type: :component do
  let(:author) { create(:user) }
  let(:comment) { create(:comment, commentable: create(:proposal), user: author) }
  let(:menu) { "#comment-moderation-#{comment.id}" }
  let(:texts) { "custom.shared.comment_sheet.moderation" }

  delegate :hide_comment_path, :hide_moderation_comment_path, :hide_moderation_user_path,
           to: "Rails.application.routes.url_helpers"

  def sign_in(user)
    allow(vc_test_controller).to receive(:current_user).and_return(user)
  end

  # The page loads the flags of its comments once; no comment here is flagged.
  before { vc_test_controller.instance_variable_set(:@comment_flags, {}) }

  describe "for who moderates" do
    before { sign_in(create(:administrator).user) }

    it "keeps both steps of moderation in one menu behind a button at the end of the row" do
      render_inline(Comments::SheetActionsComponent.new(comment))

      expect(page).to have_css(".dt-comment-moderation button[type='button']" \
                               "[data-toggle='comment-moderation-#{comment.id}']" \
                               "[aria-label='#{I18n.t("#{texts}.title")}']")
      expect(page).to have_css("#{menu}.dropdown-pane[data-dropdown] .dt-comment-moderation--label",
                               text: I18n.t("#{texts}.title"))
      expect(page).to have_css("#{menu} a[href='#{hide_moderation_comment_path(comment)}']" \
                               "[data-method='put'][data-remote='true']", text: I18n.t("#{texts}.hide_comment"))
      expect(page).to have_css("#{menu} a.-danger[href='#{hide_moderation_user_path(comment.user_id)}']" \
                               "[data-method='put']", text: I18n.t("#{texts}.hide_author"))
      expect(page).not_to have_css(".delete-comment")
    end

    it "says in the question before each step what will happen" do
      render_inline(Comments::SheetActionsComponent.new(comment))

      expect(page).to have_css("#{menu} a[data-confirm='#{I18n.t("#{texts}.confirm_hide_comment")}']")
      expect(page).to have_css("#{menu} a[data-confirm='#{I18n.t("#{texts}.confirm_hide_author")}']")
    end

    it "marks the menu as something the user view of the studio does not show" do
      render_inline(Comments::SheetActionsComponent.new(comment))

      expect(page).to have_css(".dt-comment-moderation.js-moderation-actions.js-studio-hide-on-preview #{menu}")
      expect(page).not_to have_css(".js-flag-actions.js-studio-hide-on-preview")
    end

    it "offers the own comment to remove, without a menu" do
      own = create(:comment, commentable: create(:proposal), user: vc_test_controller.current_user)

      render_inline(Comments::SheetActionsComponent.new(own))

      expect(page).to have_css("form[action='#{hide_comment_path(own)}'] button.delete-comment",
                               text: I18n.t("comments.actions.delete"))
      expect(page).not_to have_css(".dt-comment-moderation")
      expect(page).not_to have_css(".js-studio-hide-on-preview")
    end
  end

  describe "for citizens" do
    it "shows no menu on the comment of somebody else" do
      sign_in(create(:user))

      render_inline(Comments::SheetActionsComponent.new(comment))

      expect(page).to have_css(".js-flag-actions")
      expect(page).not_to have_css(".dt-comment-moderation")
      expect(page).not_to have_css(".delete-comment")
    end

    it "lets who wrote the comment remove it" do
      sign_in(author)

      render_inline(Comments::SheetActionsComponent.new(comment))

      expect(page).to have_css("form[action='#{hide_comment_path(comment)}'] button.delete-comment")
      expect(page).not_to have_css(".dt-comment-moderation")
    end

    it "shows visitors who are not signed in neither a menu nor the removing" do
      sign_in(nil)

      render_inline(Comments::SheetActionsComponent.new(comment))

      expect(page).not_to have_css(".dt-comment-moderation")
      expect(page).not_to have_css(".delete-comment")
    end
  end
end

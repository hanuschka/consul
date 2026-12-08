require "rails_helper"

describe "Adm moderation of comments", type: :request do
  include ActiveJob::TestHelper

  let!(:comment) { create(:comment) }
  let(:moderator) { create(:moderator).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def turbo_put(path)
    put path, headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  describe "unhide" do
    let(:unhide_path) { unhide_adm_moderation_comment_path(comment) }

    before { comment.hide }

    it "lets a moderator restore the comment without any mail and logs it" do
      login_as(moderator)

      expect { turbo_put unhide_path }.not_to have_enqueued_mail

      expect(response).to have_http_status(:ok)
      expect(comment.reload).not_to be_hidden
      expect(Activity.on(comment).pluck(:action, :user_id)).to eq([["restore", moderator.id]])
    end

    it "refuses a plain user" do
      login_as(create(:user))

      turbo_put unhide_path

      expect(response).to redirect_to(root_path)
      expect(comment.reload).to be_hidden
    end

    it "refuses a projekt manager, even one who manages every projekt" do
      login_as(create(:projekt_manager, :manage_all).user)

      turbo_put unhide_path

      expect(response).to redirect_to(root_path)
      expect(comment.reload).to be_hidden
    end

    it "refuses to restore a comment that is not hidden" do
      comment.restore
      login_as(moderator)

      turbo_put unhide_path

      expect(response).to redirect_to(root_path)
      expect(Activity.on(comment)).to be_empty
    end
  end

  describe "ignore_flag" do
    let(:ignore_path) { ignore_flag_adm_moderation_comment_path(comment) }

    it "lets a moderator ignore the flags" do
      login_as(moderator)

      turbo_put ignore_path

      expect(response).to have_http_status(:ok)
      expect(comment.reload.ignored_flag_at).to be_present
    end

    it "refuses a plain user" do
      login_as(create(:user))

      turbo_put ignore_path

      expect(response).to redirect_to(root_path)
      expect(comment.reload.ignored_flag_at).to be_nil
    end

    it "refuses a projekt manager, even one who manages every projekt" do
      login_as(create(:projekt_manager, :manage_all).user)

      turbo_put ignore_path

      expect(response).to redirect_to(root_path)
      expect(comment.reload.ignored_flag_at).to be_nil
    end
  end
end

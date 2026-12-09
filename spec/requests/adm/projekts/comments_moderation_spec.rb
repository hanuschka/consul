require "rails_helper"

describe "Adm projekt comment moderation", type: :request do
  include ActiveJob::TestHelper

  let(:projekt_phase) { create(:proposal_phase) }
  let(:projekt) { projekt_phase.projekt }
  let!(:comment) { create(:comment, commentable: projekt_phase) }
  let(:admin) { create(:administrator).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def sign_in_with(*permissions, on: projekt)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: on, projekt_manager: manager)
    login_as(manager.user)
    manager
  end

  def turbo_put(path)
    put path, headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  describe "unhide" do
    let(:unhide_path) { unhide_adm_projekts_phase_comment_path(projekt_phase, comment) }

    before { comment.hide }

    it "restores the comment and logs the restore without any mail" do
      manager = sign_in_with(:moderate)

      expect { turbo_put unhide_path }.not_to have_enqueued_mail

      expect(response).to have_http_status(:ok)
      expect(comment.reload).not_to be_hidden
      expect(Activity.on(comment).pluck(:action, :user_id)).to eq([["restore", manager.user.id]])
    end

    it "refuses a manager with only 'manage'" do
      sign_in_with(:manage)

      turbo_put unhide_path

      expect(response).to redirect_to(root_path)
      expect(comment.reload).to be_hidden
    end

    it "refuses to restore a comment that is not hidden" do
      comment.restore
      login_as(admin)

      turbo_put unhide_path

      expect(response).to redirect_to(root_path)
      expect(Activity.on(comment)).to be_empty
    end

    context "with a comment of another phase" do
      let!(:foreign_comment) { create(:comment) }
      let(:foreign_path) { unhide_adm_projekts_phase_comment_path(projekt_phase, foreign_comment) }

      before { foreign_comment.hide }

      # pins today's behaviour: the comment is looked up without the phase of the URL
      it "still restores it for an admin" do
        login_as(admin)

        turbo_put foreign_path

        expect(response).to have_http_status(:ok)
        expect(foreign_comment.reload).not_to be_hidden
      end

      it "authorizes against the projekt of the comment, not the one in the URL" do
        sign_in_with(:moderate)

        turbo_put foreign_path

        expect(response).to redirect_to(root_path)
        expect(foreign_comment.reload).to be_hidden
      end
    end
  end

  describe "ignore_flag" do
    let(:ignore_path) { ignore_flag_adm_projekts_phase_comment_path(projekt_phase, comment) }

    it "lets a manager with 'moderate' ignore the flags" do
      sign_in_with(:moderate)

      turbo_put ignore_path

      expect(response).to have_http_status(:ok)
      expect(comment.reload.ignored_flag_at).to be_present
    end

    it "refuses a manager with only 'manage'" do
      sign_in_with(:manage)

      turbo_put ignore_path

      expect(response).to redirect_to(root_path)
      expect(comment.reload.ignored_flag_at).to be_nil
    end

    it "refuses to ignore the flags of a hidden comment" do
      comment.hide
      login_as(admin)

      turbo_put ignore_path

      expect(response).to redirect_to(root_path)
      expect(comment.reload.ignored_flag_at).to be_nil
    end

    context "with a comment of another phase" do
      let(:foreign_comment) { create(:comment) }

      # pins today's behaviour: the comment is looked up without the phase of the URL
      it "still ignores the flags for an admin" do
        login_as(admin)

        turbo_put ignore_flag_adm_projekts_phase_comment_path(projekt_phase, foreign_comment)

        expect(response).to have_http_status(:ok)
        expect(foreign_comment.reload.ignored_flag_at).to be_present
      end
    end
  end
end

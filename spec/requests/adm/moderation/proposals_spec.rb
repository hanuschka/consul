require "rails_helper"

describe "Adm moderation of proposals", type: :request do
  include ActiveJob::TestHelper

  let!(:proposal) { create(:proposal) }
  let(:moderator) { create(:moderator).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def turbo_put(path)
    put path, headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  describe "hide" do
    let(:hide_path) { hide_adm_moderation_proposal_path(proposal) }

    it "lets a moderator hide the proposal and logs it" do
      login_as(moderator)

      turbo_put hide_path

      expect(response).to have_http_status(:ok)
      expect(proposal.reload).to be_hidden
      expect(Activity.on(proposal).pluck(:action, :user_id)).to eq([["hide", moderator.id]])
    end

    it "refuses a plain user" do
      login_as(create(:user))

      turbo_put hide_path

      expect(response).to redirect_to(root_path)
      expect(proposal.reload).not_to be_hidden
    end

    it "refuses a projekt manager, even one who manages every projekt" do
      login_as(create(:projekt_manager, :manage_all).user)

      turbo_put hide_path

      expect(response).to redirect_to(root_path)
      expect(proposal.reload).not_to be_hidden
    end
  end

  describe "ignore_flag" do
    let(:ignore_path) { ignore_flag_adm_moderation_proposal_path(proposal) }

    it "lets a moderator ignore the flags" do
      login_as(moderator)

      turbo_put ignore_path

      expect(response).to have_http_status(:ok)
      expect(proposal.reload.ignored_flag_at).to be_present
    end

    # pins today's behaviour: the lookup skips hidden proposals, so the request raises
    it "does not find a hidden proposal" do
      proposal.hide
      login_as(moderator)

      expect { turbo_put ignore_path }.to raise_error(ActiveRecord::RecordNotFound)
      expect(Proposal.with_hidden.find(proposal.id).ignored_flag_at).to be_nil
    end

    it "refuses a plain user" do
      login_as(create(:user))

      turbo_put ignore_path

      expect(response).to redirect_to(root_path)
      expect(proposal.reload.ignored_flag_at).to be_nil
    end

    it "refuses a projekt manager, even one who manages every projekt" do
      login_as(create(:projekt_manager, :manage_all).user)

      turbo_put ignore_path

      expect(response).to redirect_to(root_path)
      expect(proposal.reload.ignored_flag_at).to be_nil
    end
  end

  describe "unhide" do
    it "has no route, a hidden proposal can only be restored from the projekt view" do
      hide_path = hide_adm_moderation_proposal_path(proposal)
      unhide_path = hide_path.sub(/hide\z/, "unhide")

      expect { Rails.application.routes.recognize_path(hide_path, method: :put) }.not_to raise_error
      expect { Rails.application.routes.recognize_path(unhide_path, method: :put) }
        .to raise_error(ActionController::RoutingError)
      expect(Rails.application.routes.url_helpers).not_to respond_to(:unhide_adm_moderation_proposal_path)
    end
  end
end

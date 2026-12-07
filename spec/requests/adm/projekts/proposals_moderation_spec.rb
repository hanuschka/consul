require "rails_helper"

describe "Adm projekt proposal moderation", type: :request do
  include ActiveJob::TestHelper

  let(:projekt_phase) { create(:proposal_phase) }
  let(:projekt) { projekt_phase.projekt }
  let!(:proposal) { create(:proposal, projekt_phase: projekt_phase, admin_accepted: false) }
  let(:admin) { create(:administrator).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def sign_in_with(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    login_as(manager.user)
    manager
  end

  def turbo_put(path)
    put path, headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  def turbo_delete(path, params: {})
    delete path, params: params, headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  def store_group_with(*contributions)
    group = SimilarContributionGroup.create!(projekt: projekt)

    contributions.each do |contribution|
      SimilarContributionMembership.attach(
        group: group, contribution: contribution, relevance: 80, reason: "same topic"
      )
    end

    group
  end

  describe "similar contributions popup" do
    let(:popup_path) { similar_contributions_adm_projekts_phase_proposal_path(projekt_phase, proposal) }

    it "says so when no similar contributions are stored" do
      login_as(admin)

      get popup_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("adm.projekts.similar_contributions.popup.empty"))
    end

    it "lists the other members of the stored group" do
      other = create(:proposal, projekt_phase: projekt_phase, title: "Bike lane on Main Street")
      store_group_with(proposal, other)
      login_as(admin)

      get popup_path

      expect(response.body).to include("Bike lane on Main Street")
    end

    it "does not change anything" do
      other = create(:proposal, projekt_phase: projekt_phase)
      store_group_with(proposal, other)
      login_as(admin)

      expect { get popup_path }.not_to change { [SimilarContributionMembership.count, SimilarContributionExclusion.count] }
    end

    it "is open to a manager who only moderates" do
      sign_in_with(:moderate)

      get popup_path

      expect(response).to have_http_status(:ok)
    end

    it "is refused a manager without a content permission" do
      sign_in_with(:review)

      get popup_path

      expect(response).to redirect_to(root_path)
    end
  end

  describe "excluding a similar contribution" do
    let!(:other) { create(:proposal, projekt_phase: projekt_phase, title: "Bike lane on Main Street") }
    let(:exclude_path) { exclude_similar_contribution_adm_projekts_phase_proposal_path(projekt_phase, proposal) }

    before { store_group_with(proposal, other) }

    it "records the exclusion and takes the other proposal out of the group" do
      login_as(admin)

      expect { turbo_delete exclude_path, params: { excluded_id: other.id } }
        .to change(SimilarContributionExclusion, :count).by(1)

      expect(SimilarContributionExclusion.between?(proposal, other)).to be true
      expect(other.reload.similar_contribution_membership).to be_nil
      expect(proposal.reload.similar_contribution_membership).to be_present
    end

    it "redirects back to the proposal with a notice" do
      login_as(admin)

      turbo_delete exclude_path, params: { excluded_id: other.id }

      expect(response).to redirect_to(adm_projekts_phase_proposal_path(projekt_phase, proposal))
      expect(flash[:notice]).to eq(I18n.t("adm.projekts.similar_contributions.excluded"))
    end

    it "remembers who excluded it" do
      manager = sign_in_with(:manage)

      turbo_delete exclude_path, params: { excluded_id: other.id }

      expect(SimilarContributionExclusion.last.excluded_by).to eq(manager.user)
    end

    %i[moderate approve].each do |permission|
      it "is refused a manager with only '#{permission}'" do
        sign_in_with(permission)

        expect { turbo_delete exclude_path, params: { excluded_id: other.id } }
          .not_to change(SimilarContributionExclusion, :count)

        expect(response).to redirect_to(root_path)
        expect(other.reload.similar_contribution_membership).to be_present
      end
    end

    it "does not find a proposal of an unrelated projekt" do
      stranger = create(:proposal)
      login_as(admin)

      expect { turbo_delete exclude_path, params: { excluded_id: stranger.id } }
        .to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe "hide" do
    let(:hide_path) { hide_adm_projekts_phase_proposal_path(projekt_phase, proposal) }

    it "lets a manager with 'moderate' hide the proposal" do
      manager = sign_in_with(:moderate)

      turbo_put hide_path

      expect(response).to have_http_status(:ok)
      expect(proposal.reload).to be_hidden
      expect(Activity.on(proposal).pluck(:action, :user_id)).to eq([["hide", manager.user.id]])
    end

    %i[manage approve].each do |permission|
      it "refuses a manager with only '#{permission}'" do
        sign_in_with(permission)

        turbo_put hide_path

        expect(response).to redirect_to(root_path)
        expect(proposal.reload).not_to be_hidden
      end
    end

    it "does not find a proposal of another phase" do
      other_phase = create(:proposal_phase)
      login_as(admin)

      expect { turbo_put hide_adm_projekts_phase_proposal_path(other_phase, proposal) }
        .to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe "unhide" do
    let(:unhide_path) { unhide_adm_projekts_phase_proposal_path(projekt_phase, proposal) }

    context "when the proposal is hidden" do
      before { proposal.hide }

      it "restores it and logs the restore without any mail" do
        manager = sign_in_with(:moderate)

        expect { turbo_put unhide_path }.not_to have_enqueued_mail

        expect(response).to have_http_status(:ok)
        expect(proposal.reload).not_to be_hidden
        expect(Activity.on(proposal).pluck(:action, :user_id)).to eq([["restore", manager.user.id]])
      end

      it "restores it for an admin" do
        login_as(admin)

        turbo_put unhide_path

        expect(proposal.reload).not_to be_hidden
      end

      it "refuses a manager with only 'manage'" do
        sign_in_with(:manage)

        turbo_put unhide_path

        expect(response).to redirect_to(root_path)
        expect(proposal.reload).to be_hidden
      end

      it "finds the hidden proposal inside its own phase only" do
        other_phase = create(:proposal_phase)
        login_as(admin)

        expect { turbo_put unhide_adm_projekts_phase_proposal_path(other_phase, proposal) }
          .to raise_error(ActiveRecord::RecordNotFound)
      end
    end

    it "refuses to restore a proposal that is not hidden" do
      login_as(admin)

      turbo_put unhide_path

      expect(response).to redirect_to(root_path)
      expect(Activity.on(proposal)).to be_empty
    end
  end

  describe "ignore_flag" do
    let(:ignore_path) { ignore_flag_adm_projekts_phase_proposal_path(projekt_phase, proposal) }

    it "lets a manager with 'moderate' ignore the flags" do
      sign_in_with(:moderate)

      turbo_put ignore_path

      expect(response).to have_http_status(:ok)
      expect(proposal.reload.ignored_flag_at).to be_present
    end

    it "refuses a manager with only 'manage'" do
      sign_in_with(:manage)

      turbo_put ignore_path

      expect(response).to redirect_to(root_path)
      expect(proposal.reload.ignored_flag_at).to be_nil
    end

    it "refuses a second ignore and keeps the first timestamp" do
      proposal.ignore_flag
      first_time = proposal.reload.ignored_flag_at
      login_as(admin)

      turbo_put ignore_path

      expect(response).to redirect_to(root_path)
      expect(proposal.reload.ignored_flag_at).to eq(first_time)
    end

    it "refuses to ignore the flags of a hidden proposal" do
      proposal.hide
      login_as(admin)

      turbo_put ignore_path

      expect(response).to redirect_to(root_path)
      expect(proposal.reload.ignored_flag_at).to be_nil
    end
  end

  describe "WhatsApp moderation decision push" do
    let(:hide_path) { hide_adm_projekts_phase_proposal_path(projekt_phase, proposal) }
    let(:toggle_path) { toggle_admin_accepted_adm_projekts_phase_proposal_path(projekt_phase, proposal) }

    def toggle_admin_accepted(value)
      patch toggle_path, params: { proposal: { admin_accepted: value }}, as: :turbo_stream
    end

    before { login_as(admin) }

    context "when WhatsApp is enabled" do
      before { allow(Whatsapp).to receive(:enabled?).and_return(true) }

      it "enqueues the push when the proposal is hidden" do
        expect { turbo_put hide_path }
          .to have_enqueued_job(Whatsapp::NotifyProposalStatusJob).with(proposal.id, "moderation_decision")
      end

      it "enqueues the push when the admin acceptance changes" do
        expect { toggle_admin_accepted("1") }
          .to have_enqueued_job(Whatsapp::NotifyProposalStatusJob).with(proposal.id, "moderation_decision")
      end

      it "enqueues nothing when the acceptance stays as it was" do
        expect { toggle_admin_accepted("0") }.not_to have_enqueued_job(Whatsapp::NotifyProposalStatusJob)
      end

      it "enqueues nothing when only the flags are ignored" do
        expect { turbo_put ignore_flag_adm_projekts_phase_proposal_path(projekt_phase, proposal) }
          .not_to have_enqueued_job(Whatsapp::NotifyProposalStatusJob)
      end
    end

    context "when WhatsApp is disabled" do
      before { allow(Whatsapp).to receive(:enabled?).and_return(false) }

      it "enqueues nothing when the proposal is hidden" do
        expect { turbo_put hide_path }.not_to have_enqueued_job(Whatsapp::NotifyProposalStatusJob)

        expect(proposal.reload).to be_hidden
      end

      it "enqueues nothing when the admin acceptance changes" do
        expect { toggle_admin_accepted("1") }.not_to have_enqueued_job(Whatsapp::NotifyProposalStatusJob)

        expect(proposal.reload.admin_accepted).to be true
      end
    end
  end
end

require "rails_helper"

describe "Adm milestone statuses", type: :request do
  let(:admin) { create(:administrator).user }
  let(:statuses_path) { adm_projekts_milestone_statuses_path }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  describe "writing as an administrator" do
    before { login_as(admin) }

    describe "POST create" do
      it "creates the status and returns to the status list" do
        expect do
          post statuses_path, params: { milestone_status: { name: "In planning", description: "Not started" }}
        end.to change(Milestone::Status, :count).by(1)

        expect(response).to redirect_to(statuses_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.milestone_statuses.create.success")
        expect(Milestone::Status.last).to have_attributes(name: "In planning", description: "Not started")
      end

      it "renders the form again without a name" do
        expect { post statuses_path, params: { milestone_status: { name: "", description: "Not started" }} }
          .not_to change(Milestone::Status, :count)

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    describe "PATCH update" do
      let!(:status) { create(:adm_milestone_status, name: "In planning") }

      it "saves the change and returns to the status list" do
        patch adm_projekts_milestone_status_path(status), params: { milestone_status: { name: "In progress" }}

        expect(response).to redirect_to(statuses_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.milestone_statuses.update.success")
        expect(status.reload.name).to eq "In progress"
      end

      it "renders the form again for an empty name and keeps the status" do
        patch adm_projekts_milestone_status_path(status), params: { milestone_status: { name: "" }}

        expect(response).to have_http_status(:unprocessable_entity)
        expect(status.reload.name).to eq "In planning"
      end
    end

    describe "DELETE destroy" do
      let!(:status) { create(:adm_milestone_status) }

      it "hides the status instead of deleting the row" do
        expect { delete adm_projekts_milestone_status_path(status) }
          .to change(Milestone::Status, :count).by(-1)

        expect(response).to redirect_to(statuses_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.milestone_statuses.destroy.success")
        expect(Milestone::Status.unscoped.find(status.id).hidden_at).to be_present
      end

      it "keeps the milestones that used the status" do
        milestone = create(:notification_milestone, status_id: status.id)

        delete adm_projekts_milestone_status_path(status)

        expect(Milestone.exists?(milestone.id)).to be true
      end
    end
  end

  describe "access" do
    let!(:status) { create(:adm_milestone_status, name: "In planning") }

    def attempt_writes
      [
        [:post, statuses_path, { milestone_status: { name: "New status" }}],
        [:patch, adm_projekts_milestone_status_path(status), { milestone_status: { name: "Changed" }}],
        [:delete, adm_projekts_milestone_status_path(status), {}]
      ].map do |verb, path, params|
        public_send(verb, path, params: params)
        [response.location, flash[:notice], flash[:alert]]
      end
    end

    shared_examples "refused to write milestone statuses" do
      it "redirects every write to the root page with the not-authorized alert" do
        outcomes = nil

        expect { outcomes = attempt_writes }
          .not_to change { [Milestone::Status.count, status.reload.name] }

        expect(outcomes.map(&:first)).to all(eq(root_url))
        expect(outcomes.map(&:last)).to all(eq(I18n.t("adm.not_authorized")))
      end
    end

    context "as an administrator" do
      before { login_as(admin) }

      it "creates, updates and deletes statuses" do
        outcomes = attempt_writes

        expect(outcomes.map { |outcome| outcome[1] }).to all(be_present)
        expect(outcomes.map(&:last)).to all(be_nil)
      end
    end

    context "as a projekt manager who manages all projekts" do
      before { login_as(create(:projekt_manager, :manage_all).user) }

      it_behaves_like "refused to write milestone statuses"
    end

    context "as a projekt manager with 'manage' on a projekt" do
      before do
        manager = create(:projekt_manager)
        create(:projekt_manager_assignment, :manage, projekt: create(:projekt), projekt_manager: manager)
        login_as(manager.user)
      end

      it_behaves_like "refused to write milestone statuses"
    end

    context "as a plain user" do
      before { login_as(create(:user)) }

      it_behaves_like "refused to write milestone statuses"
    end
  end
end

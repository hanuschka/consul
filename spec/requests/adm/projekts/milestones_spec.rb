require "rails_helper"

describe "Adm milestones", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:notification_milestone_phase, projekt: projekt) }
  let(:subscriber) { create(:user) }
  let(:milestones_path) { milestones_adm_projekts_phase_path(phase) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    ProjektSubscription.follow!(user: subscriber, projekt: projekt)
  end

  describe "writing as an administrator" do
    before { login_as(admin) }

    describe "POST create" do
      def create_milestone(attributes)
        post adm_projekts_phase_milestones_path(phase), params: { milestone: attributes }
      end

      it "creates the milestone on the phase and returns to the milestone list" do
        expect { create_milestone(publication_date: Date.current.iso8601, description: "Plan approved") }
          .to change { phase.milestones.count }.by(1)

        expect(response).to redirect_to(milestones_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.milestones.create.success")
        expect(phase.milestones.last.description).to eq "Plan approved"
      end

      it "accepts a status instead of a description" do
        status = create(:adm_milestone_status)

        expect { create_milestone(publication_date: Date.current.iso8601, status_id: status.id) }
          .to change { phase.milestones.count }.by(1)

        expect(phase.milestones.last.status).to eq status
      end

      it "notifies the subscribers of the projekt right away" do
        expect { create_milestone(publication_date: Date.current.iso8601, description: "Plan approved") }
          .to have_enqueued_mail(NotificationServiceMailer, :new_projekt_milestone).with(subscriber.id, anything)

        expect(Notification.where(user: subscriber, notifiable: phase)).to exist
      end

      it "notifies the subscribers even when the publication date lies in the future" do
        # pins today's behaviour: the mail goes out on creation, not on the publication date
        expect { create_milestone(publication_date: 1.week.from_now.to_date.iso8601, description: "Later step") }
          .to have_enqueued_mail(NotificationServiceMailer, :new_projekt_milestone).with(subscriber.id, anything)
      end

      it "renders the form again without a publication date and notifies nobody" do
        expect { create_milestone(publication_date: "", description: "Plan approved") }
          .not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_milestone)

        expect(response).to have_http_status(:unprocessable_entity)
        expect(phase.milestones.count).to eq 0
      end

      it "renders the form again without a description and without a status" do
        create_milestone(publication_date: Date.current.iso8601, description: "")

        expect(response).to have_http_status(:unprocessable_entity)
        expect(phase.milestones.count).to eq 0
      end
    end

    describe "PATCH update" do
      let!(:milestone) { create(:notification_milestone, milestoneable: phase, description: "Old text") }

      def update_milestone(attributes)
        patch adm_projekts_phase_milestone_path(phase, milestone), params: { milestone: attributes }
      end

      it "saves the change and returns to the milestone list" do
        update_milestone(description: "New text")

        expect(response).to redirect_to(milestones_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.milestones.update.success")
        expect(milestone.reload.description).to eq "New text"
      end

      it "notifies nobody" do
        expect { update_milestone(description: "New text") }
          .not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_milestone)
      end

      it "renders the form again with an empty publication date and keeps the milestone" do
        update_milestone(publication_date: "", description: "New text")

        expect(response).to have_http_status(:unprocessable_entity)
        expect(milestone.reload.description).to eq "Old text"
      end
    end

    describe "DELETE destroy" do
      let!(:milestone) { create(:notification_milestone, milestoneable: phase) }

      def destroy_milestone
        delete adm_projekts_phase_milestone_path(phase, milestone)
      end

      it "removes the milestone and returns to the milestone list" do
        expect { destroy_milestone }.to change { phase.milestones.count }.by(-1)

        expect(response).to redirect_to(milestones_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.milestones.destroy.success")
      end

      it "notifies nobody" do
        expect { destroy_milestone }
          .not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_milestone)
      end
    end
  end

  describe "access" do
    let!(:milestone) { create(:notification_milestone, milestoneable: phase, description: "Old text") }

    def sign_in_manager(*permissions, on: projekt)
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, *permissions, projekt: on, projekt_manager: manager)
      login_as(manager.user)
    end

    def attempt_writes
      [
        [:post, adm_projekts_phase_milestones_path(phase),
         { milestone: { publication_date: Date.current.iso8601, description: "New step" }}],
        [:patch, adm_projekts_phase_milestone_path(phase, milestone),
         { milestone: { description: "Changed" }}],
        [:delete, adm_projekts_phase_milestone_path(phase, milestone), {}]
      ].map do |verb, path, params|
        public_send(verb, path, params: params)
        [response.location, flash[:notice], flash[:alert]]
      end
    end

    shared_examples "allowed to write milestones" do
      it "creates, updates and deletes milestones" do
        outcomes = attempt_writes

        expect(outcomes.map { |outcome| outcome[1] }).to all(be_present)
        expect(outcomes.map(&:last)).to all(be_nil)
      end
    end

    shared_examples "refused to write milestones" do
      it "redirects every write to the root page with the not-authorized alert" do
        outcomes = nil

        expect { outcomes = attempt_writes }
          .not_to change { [Milestone.count, milestone.reload.description] }

        expect(outcomes.map(&:first)).to all(eq(root_url))
        expect(outcomes.map(&:last)).to all(eq(I18n.t("adm.not_authorized")))
      end
    end

    context "as an administrator" do
      before { login_as(admin) }

      it_behaves_like "allowed to write milestones"
    end

    context "as a projekt manager with 'manage' on the projekt" do
      before { sign_in_manager(:manage) }

      it_behaves_like "allowed to write milestones"
    end

    context "as a projekt manager with only 'moderate' on the projekt" do
      before { sign_in_manager(:moderate) }

      it_behaves_like "refused to write milestones"
    end

    context "as a projekt manager with 'manage' on another projekt" do
      before { sign_in_manager(:manage, on: create(:projekt)) }

      it_behaves_like "refused to write milestones"
    end

    context "as a plain user" do
      before { login_as(create(:user)) }

      it_behaves_like "refused to write milestones"
    end
  end

  describe "milestones of a budget investment" do
    let(:investment) { create(:budget_investment) }
    let(:investment_phase) { investment.budget.projekt_phase }
    let(:investment_milestones_path) do
      milestones_adm_projekts_phase_budget_investment_path(investment_phase, investment)
    end

    before do
      ProjektSubscription.follow!(user: subscriber, projekt: investment_phase.projekt)
      login_as(admin)
    end

    it "creates the milestone and returns to the investment's milestone list" do
      expect do
        post adm_projekts_phase_budget_investment_milestones_path(investment_phase, investment),
             params: { milestone: { publication_date: Date.current.iso8601, description: "Funding granted" }}
      end.to change { investment.milestones.count }.by(1)

      expect(response).to redirect_to(investment_milestones_path)
      expect(flash[:notice]).to eq I18n.t("adm.projekts.milestones.create.success")
    end

    it "notifies nobody about a new milestone" do
      expect do
        post adm_projekts_phase_budget_investment_milestones_path(investment_phase, investment),
             params: { milestone: { publication_date: Date.current.iso8601, description: "Funding granted" }}
      end.not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_milestone)
    end

    it "renders the form again for an invalid milestone" do
      post adm_projekts_phase_budget_investment_milestones_path(investment_phase, investment),
           params: { milestone: { publication_date: "", description: "Funding granted" }}

      expect(response).to have_http_status(:unprocessable_entity)
      expect(investment.milestones.count).to eq 0
    end

    it "updates the milestone and returns to the investment's milestone list" do
      milestone = create(:notification_milestone, milestoneable: investment, description: "Old text")

      patch adm_projekts_phase_budget_investment_milestone_path(investment_phase, investment, milestone),
            params: { milestone: { description: "New text" }}

      expect(response).to redirect_to(investment_milestones_path)
      expect(milestone.reload.description).to eq "New text"
    end

    it "deletes the milestone" do
      milestone = create(:notification_milestone, milestoneable: investment)

      expect do
        delete adm_projekts_phase_budget_investment_milestone_path(investment_phase, investment, milestone)
      end.to change { investment.milestones.count }.by(-1)

      expect(response).to redirect_to(investment_milestones_path)
    end

    it "refuses a projekt manager with only 'moderate' on the projekt" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :moderate, projekt: investment_phase.projekt, projekt_manager: manager)
      login_as(manager.user)

      expect do
        post adm_projekts_phase_budget_investment_milestones_path(investment_phase, investment),
             params: { milestone: { publication_date: Date.current.iso8601, description: "Funding granted" }}
      end.not_to change(Milestone, :count)

      expect(response).to redirect_to(root_path)
    end

    it "lets a projekt manager with 'manage' on the projekt create a milestone" do
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, :manage, projekt: investment_phase.projekt, projekt_manager: manager)
      login_as(manager.user)

      expect do
        post adm_projekts_phase_budget_investment_milestones_path(investment_phase, investment),
             params: { milestone: { publication_date: Date.current.iso8601, description: "Funding granted" }}
      end.to change { investment.milestones.count }.by(1)
    end
  end
end

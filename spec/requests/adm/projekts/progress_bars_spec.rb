require "rails_helper"

describe "Adm progress bars", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:notification_milestone_phase, projekt: projekt) }
  let(:progress_bars_path) { progress_bars_adm_projekts_phase_path(phase) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  describe "writing as an administrator" do
    before { login_as(admin) }

    describe "POST create" do
      def create_progress_bar(attributes)
        post adm_projekts_phase_progress_bars_path(phase), params: { progress_bar: attributes }
      end

      it "creates a secondary bar with a title and returns to the progress bar list" do
        expect { create_progress_bar(kind: "secondary", percentage: "40", title: "Planning") }
          .to change { phase.progress_bars.count }.by(1)

        expect(response).to redirect_to(progress_bars_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.progress_bars.create.success")
        expect(phase.progress_bars.last).to be_secondary
        expect(phase.progress_bars.last.percentage).to eq 40
      end

      it "creates a primary bar without a title" do
        create_progress_bar(kind: "primary", percentage: "10")

        expect(response).to redirect_to(progress_bars_path)
        expect(phase.primary_progress_bar.percentage).to eq 10
      end

      it "accepts the percentage limits 0 and 100" do
        create_progress_bar(kind: "secondary", percentage: "0", title: "Start")
        create_progress_bar(kind: "secondary", percentage: "100", title: "Done")

        expect(phase.progress_bars.pluck(:percentage)).to match_array [0, 100]
      end

      it "refuses a second primary bar on the same phase" do
        create(:adm_progress_bar, progressable: phase, kind: :primary)

        expect { create_progress_bar(kind: "primary", percentage: "20") }
          .not_to change(ProgressBar, :count)

        expect(response).to have_http_status(:unprocessable_entity)
      end

      it "allows several secondary bars" do
        create(:adm_progress_bar, progressable: phase, kind: :secondary)

        expect { create_progress_bar(kind: "secondary", percentage: "20", title: "Second") }
          .to change { phase.progress_bars.count }.by(1)
      end

      it "renders the form again for a secondary bar without a title" do
        expect { create_progress_bar(kind: "secondary", percentage: "40", title: "") }
          .not_to change(ProgressBar, :count)

        expect(response).to have_http_status(:unprocessable_entity)
      end

      ["101", "-1", "50.5", ""].each do |percentage|
        it "renders the form again for the percentage #{percentage.inspect}" do
          expect { create_progress_bar(kind: "secondary", percentage: percentage, title: "Planning") }
            .not_to change(ProgressBar, :count)

          expect(response).to have_http_status(:unprocessable_entity)
        end
      end
    end

    describe "PATCH update" do
      let!(:progress_bar) { create(:adm_progress_bar, progressable: phase, percentage: 40) }

      def update_progress_bar(attributes, bar = progress_bar)
        patch adm_projekts_phase_progress_bar_path(phase, bar), params: { progress_bar: attributes }
      end

      it "saves the change and returns to the progress bar list" do
        update_progress_bar(percentage: "75", title: "Almost done")

        expect(response).to redirect_to(progress_bars_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.progress_bars.update.success")
        expect(progress_bar.reload.percentage).to eq 75
        expect(progress_bar.title).to eq "Almost done"
      end

      it "renders the form again for a percentage above 100 and keeps the bar" do
        update_progress_bar(percentage: "150")

        expect(response).to have_http_status(:unprocessable_entity)
        expect(progress_bar.reload.percentage).to eq 40
      end

      it "still saves the existing primary bar" do
        primary = create(:adm_progress_bar, progressable: phase, kind: :primary, percentage: 10)

        update_progress_bar({ percentage: "20" }, primary)

        expect(response).to redirect_to(progress_bars_path)
        expect(primary.reload.percentage).to eq 20
      end

      it "refuses to turn a secondary bar into a second primary bar" do
        create(:adm_progress_bar, progressable: phase, kind: :primary)

        update_progress_bar(kind: "primary")

        expect(response).to have_http_status(:unprocessable_entity)
        expect(progress_bar.reload).to be_secondary
      end
    end

    describe "DELETE destroy" do
      let!(:progress_bar) { create(:adm_progress_bar, progressable: phase) }

      it "removes the bar and returns to the progress bar list" do
        expect { delete adm_projekts_phase_progress_bar_path(phase, progress_bar) }
          .to change { phase.progress_bars.count }.by(-1)

        expect(response).to redirect_to(progress_bars_path)
        expect(flash[:notice]).to eq I18n.t("adm.projekts.progress_bars.destroy.success")
      end
    end
  end

  describe "access" do
    let!(:progress_bar) { create(:adm_progress_bar, progressable: phase, percentage: 40) }

    def sign_in_manager(*permissions, on: projekt)
      manager = create(:projekt_manager)
      create(:projekt_manager_assignment, *permissions, projekt: on, projekt_manager: manager)
      login_as(manager.user)
    end

    def attempt_writes
      [
        [:post, adm_projekts_phase_progress_bars_path(phase),
         { progress_bar: { kind: "secondary", percentage: "60", title: "New bar" }}],
        [:patch, adm_projekts_phase_progress_bar_path(phase, progress_bar),
         { progress_bar: { percentage: "90" }}],
        [:delete, adm_projekts_phase_progress_bar_path(phase, progress_bar), {}]
      ].map do |verb, path, params|
        public_send(verb, path, params: params)
        [response.location, flash[:notice], flash[:alert]]
      end
    end

    shared_examples "allowed to write progress bars" do
      it "creates, updates and deletes progress bars" do
        outcomes = attempt_writes

        expect(outcomes.map { |outcome| outcome[1] }).to all(be_present)
        expect(outcomes.map(&:last)).to all(be_nil)
      end
    end

    shared_examples "refused to write progress bars" do
      it "redirects every write to the root page with the not-authorized alert" do
        outcomes = nil

        expect { outcomes = attempt_writes }
          .not_to change { [ProgressBar.count, progress_bar.reload.percentage] }

        expect(outcomes.map(&:first)).to all(eq(root_url))
        expect(outcomes.map(&:last)).to all(eq(I18n.t("adm.not_authorized")))
      end
    end

    context "as an administrator" do
      before { login_as(admin) }

      it_behaves_like "allowed to write progress bars"
    end

    context "as a projekt manager with 'manage' on the projekt" do
      before { sign_in_manager(:manage) }

      it_behaves_like "allowed to write progress bars"
    end

    context "as a projekt manager with only 'moderate' on the projekt" do
      before { sign_in_manager(:moderate) }

      it_behaves_like "refused to write progress bars"
    end

    context "as a projekt manager with 'manage' on another projekt" do
      before { sign_in_manager(:manage, on: create(:projekt)) }

      it_behaves_like "refused to write progress bars"
    end

    context "as a plain user" do
      before { login_as(create(:user)) }

      it_behaves_like "refused to write progress bars"
    end
  end

  describe "progress bars of a budget investment" do
    let(:investment) { create(:budget_investment) }
    let(:investment_phase) { investment.budget.projekt_phase }
    let(:investment_bars_path) do
      progress_bars_adm_projekts_phase_budget_investment_path(investment_phase, investment)
    end

    before { login_as(admin) }

    it "creates a bar and returns to the investment's progress bar list" do
      expect do
        post adm_projekts_phase_budget_investment_progress_bars_path(investment_phase, investment),
             params: { progress_bar: { kind: "primary", percentage: "30" }}
      end.to change { investment.progress_bars.count }.by(1)

      expect(response).to redirect_to(investment_bars_path)
    end

    it "refuses a second primary bar on the investment" do
      create(:adm_progress_bar, progressable: investment, kind: :primary)

      post adm_projekts_phase_budget_investment_progress_bars_path(investment_phase, investment),
           params: { progress_bar: { kind: "primary", percentage: "30" }}

      expect(response).to have_http_status(:unprocessable_entity)
      expect(investment.progress_bars.count).to eq 1
    end

    it "updates a bar" do
      bar = create(:adm_progress_bar, progressable: investment, percentage: 40)

      patch adm_projekts_phase_budget_investment_progress_bar_path(investment_phase, investment, bar),
            params: { progress_bar: { percentage: "55" }}

      expect(response).to redirect_to(investment_bars_path)
      expect(bar.reload.percentage).to eq 55
    end

    it "deletes a bar" do
      bar = create(:adm_progress_bar, progressable: investment)

      expect do
        delete adm_projekts_phase_budget_investment_progress_bar_path(investment_phase, investment, bar)
      end.to change { investment.progress_bars.count }.by(-1)
    end
  end
end

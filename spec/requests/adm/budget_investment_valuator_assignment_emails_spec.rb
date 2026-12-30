require "rails_helper"

# A valuator learns that a budget proposal was assigned to them for the criteria check.
describe "Email to a valuator assigned to a budget proposal", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:investment) { create(:budget_investment) }
  let(:projekt_phase) { investment.budget.projekt_phase }
  let(:valuator) { create(:valuator) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    investment.budget.valuators << valuator
    login_as(admin)
  end

  def save_people(frame, **fields)
    patch frame_update_adm_projekts_phase_budget_investment_path(projekt_phase, investment),
          params: { budget_investment: fields },
          headers: { "Turbo-Frame" => frame, "Accept" => "text/vnd.turbo-stream.html" }
  end

  def save_valuators(*valuators)
    save_people("investment_valuators", valuator_ids: [""] + valuators.map(&:id))
  end

  it "mails the valuator ticked in the people tab" do
    expect { save_valuators(valuator) }
      .to have_enqueued_mail(Mailer, :new_valuator_assignment)
      .with(having_attributes(valuator_id: valuator.id, investment_id: investment.id))

    expect(investment.reload.valuators).to eq [valuator]
  end

  it "addresses the mail to the valuator's account" do
    save_valuators(valuator)
    assignment = Budget::ValuatorAssignment.find_by!(valuator: valuator, investment: investment)

    expect(Mailer.new_valuator_assignment(assignment).to).to eq [valuator.user.email]
  end

  it "does not mail valuators who were already assigned" do
    save_valuators(valuator)

    expect { save_valuators(valuator) }.not_to have_enqueued_mail(Mailer, :new_valuator_assignment)

    expect(investment.reload.valuators).to eq [valuator]
  end

  it "does not mail a valuator who is removed" do
    save_valuators(valuator)

    expect { save_valuators }.not_to have_enqueued_mail(Mailer, :new_valuator_assignment)

    expect(investment.reload.valuators).to be_empty
  end

  # pins today's behaviour: every new assignment mails, so removing and ticking a valuator again
  # sends the same notice a second time
  it "mails the valuator again after being removed and ticked again" do
    save_valuators(valuator)
    save_valuators

    expect { save_valuators(valuator) }
      .to have_enqueued_mail(Mailer, :new_valuator_assignment)
      .with(having_attributes(valuator_id: valuator.id))
  end

  context "with a valuator group" do
    let(:group) { ValuatorGroup.create!(name: "Building office") }
    let!(:colleague) { create(:valuator, valuator_group: group) }

    before { valuator.update!(valuator_group: group) }

    def save_groups(*groups)
      save_people("investment_valuator_groups", valuator_group_ids: [""] + groups.map(&:id))
    end

    # The accounts the queued notices go to.
    def recipients
      enqueued_jobs.map { |job| ActiveJob::Arguments.deserialize(job["arguments"]) }
                   .select { |arguments| arguments[1] == "new_valuator_assignment" }
                   .flat_map { |arguments| Mailer.new_valuator_assignment(*arguments.last[:args]).to }
    end

    it "mails every member once and lets them open the proposal" do
      set_setting("process.budgets", "true")
      save_groups(group)

      expect(investment.reload.valuator_groups).to eq [group]
      expect(recipients).to contain_exactly(valuator.user.email, colleague.user.email)

      login_as(colleague.user)
      get edit_adm_valuation_investment_path(investment)
      expect(response).to have_http_status(:ok)
    end

    it "does not mail anybody outside the group" do
      create(:valuator, valuator_group: ValuatorGroup.create!(name: "Parks office"))

      save_groups(group)

      expect(recipients).to contain_exactly(valuator.user.email, colleague.user.email)
    end

    it "does not mail the members again when the group is saved again" do
      save_groups(group)

      expect { save_groups(group) }.not_to have_enqueued_mail(Mailer, :new_valuator_assignment)
    end

    it "mails a member once who was ticked individually before" do
      save_valuators(valuator)
      save_groups(group)

      expect(recipients).to contain_exactly(valuator.user.email, colleague.user.email)
    end

    it "mails a member once who is ticked individually afterwards" do
      save_groups(group)
      save_valuators(valuator)

      expect(investment.reload.valuators).to eq [valuator]
      expect(recipients).to contain_exactly(valuator.user.email, colleague.user.email)
    end
  end
end

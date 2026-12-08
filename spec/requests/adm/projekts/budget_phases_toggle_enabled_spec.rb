require "rails_helper"

describe "Adm switching a budget phase on and off", type: :request do
  let(:phase) { create(:budget_phase) }
  let(:projekt) { phase.projekt }
  let(:budget_phase) { phase.reload.budget.phases.find_by!(kind: "informing") }
  let(:actor) { create(:administrator).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(actor)
  end

  def toggle(record)
    patch toggle_enabled_adm_projekts_phase_budget_phase_path(phase, record),
          headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end

  def manager_user(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  it "switches an enabled phase off and answers with the refreshed table body" do
    toggle(budget_phase)

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq "text/vnd.turbo-stream.html"
    expect(response.body).to include "budget_phases_table_body"
    expect(budget_phase.reload).not_to be_enabled
  end

  it "switches a disabled phase on" do
    budget_phase.update_column(:enabled, false)

    toggle(budget_phase)

    expect(budget_phase.reload).to be_enabled
  end

  it "crashes for a phase without a budget" do
    phase_id = budget_phase.id
    phase.budget.destroy!

    # pins today's behaviour: set_budget_phase calls phases on a nil budget
    expect {
      patch toggle_enabled_adm_projekts_phase_budget_phase_path(phase, phase_id),
            headers: { "Accept" => "text/vnd.turbo-stream.html" }
    }.to raise_error(NoMethodError)
  end

  context "as a projekt manager with manage on the projekt" do
    let(:actor) { manager_user(:manage) }

    it "may switch the phase" do
      toggle(budget_phase)

      expect(budget_phase.reload).not_to be_enabled
    end
  end

  context "as a projekt manager with another permission only" do
    let(:actor) { manager_user(:moderate) }

    it "is redirected" do
      toggle(budget_phase)

      expect(response).to redirect_to root_path
      expect(budget_phase.reload).to be_enabled
    end
  end

  context "as a plain user" do
    let(:actor) { create(:user) }

    it "is redirected" do
      toggle(budget_phase)

      expect(response).to redirect_to root_path
      expect(budget_phase.reload).to be_enabled
    end
  end
end

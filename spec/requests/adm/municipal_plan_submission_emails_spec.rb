require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

describe "Emails when a municipal plan is submitted for release", type: :request do
  include ActiveJob::TestHelper

  let(:officer) { create(:municipal_plan_officer) }
  let(:plan) { create(:municipal_plan, responsible: officer) }
  let!(:admin) { create(:administrator).user }
  let!(:manager) { create(:municipal_plan_officer, manage_all: true).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Setting).to receive(:[]).and_call_original
    allow(Setting).to receive(:[]).with("process.municipal_plans").and_return(true)
  end

  def submit_plan(municipal_plan = plan)
    patch submit_adm_municipal_plans_municipal_plan_path(municipal_plan)
  end

  it "mails submitted_for_release to every administrator and managing officer" do
    login_as(officer.user)

    expect { submit_plan }
      .to have_enqueued_mail(MunicipalPlanMailer, :submitted_for_release).with(plan, admin).once
      .and have_enqueued_mail(MunicipalPlanMailer, :submitted_for_release).with(plan, manager).once
      .and not_have_enqueued_mail(MunicipalPlanMailer, :submitted_for_release).with(plan, officer.user)

    expect(plan.reload.submitted_at).to be_present
    expect(response).to redirect_to(adm_municipal_plans_municipal_plan_path(plan))
  end

  # pins today's behaviour: nothing stops a second submission, every press mails again
  it "mails again when the plan is submitted a second time" do
    login_as(officer.user)
    submit_plan

    expect { submit_plan }
      .to have_enqueued_mail(MunicipalPlanMailer, :submitted_for_release).with(plan, admin).once
  end

  # pins today's behaviour: the administrator who submits is among the recipients
  it "mails the administrator who submits the plan as well" do
    login_as(admin)

    expect { submit_plan }
      .to have_enqueued_mail(MunicipalPlanMailer, :submitted_for_release).with(plan, admin)
  end

  it "sends nothing when the plan is incomplete" do
    plan.topic_assignments.destroy_all
    login_as(officer.user)

    expect { submit_plan }.not_to have_enqueued_mail(MunicipalPlanMailer, :submitted_for_release)

    expect(plan.reload.submitted_at).to be_nil
  end

  it "sends nothing when an officer submits a plan assigned to someone else" do
    login_as(create(:municipal_plan_officer).user)

    expect do
      expect { submit_plan }.to raise_error(ActiveRecord::RecordNotFound)
    end.not_to have_enqueued_mail(MunicipalPlanMailer, :submitted_for_release)
  end

  it "sends nothing when the plan is released" do
    plan.update!(submitted_at: Time.current)
    login_as(admin)

    expect { patch release_adm_municipal_plans_municipal_plan_path(plan) }
      .not_to have_enqueued_mail(MunicipalPlanMailer)

    expect(plan.reload).to be_published
  end
end

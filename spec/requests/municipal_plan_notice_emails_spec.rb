require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

describe "Emails about a notice on a municipal plan", type: :request do
  include ActiveJob::TestHelper

  let(:officer) { create(:municipal_plan_officer) }
  let(:plan) { create(:municipal_plan, :published, responsible: officer) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Setting).to receive(:[]).and_call_original
    allow(Setting).to receive(:[]).with("process.municipal_plans").and_return(true)
  end

  def submit(attributes)
    post municipal_plan_notices_path(plan), params: { municipal_plan_notice: attributes }
  end

  it "mails notice_submitted to the officer the plan is assigned to" do
    expect { submit(email: "anna@example.org", body: "Eine Frage") }
      .to have_enqueued_mail(MunicipalPlanMailer, :notice_submitted)
      .with(an_instance_of(MunicipalPlan::Notice), officer.user.email).once

    expect(plan.notices.last.body).to eq "Eine Frage"
    expect(response).to redirect_to(municipal_plan_path(plan))
  end

  it "mails the system mailbox of the plan as well" do
    plan.update!(system_mailbox_email: "postfach@stadt.example")

    expect { submit(email: "anna@example.org", body: "Eine Frage") }
      .to have_enqueued_mail(MunicipalPlanMailer, :notice_submitted)
      .with(an_instance_of(MunicipalPlan::Notice), "postfach@stadt.example")
      .and have_enqueued_mail(MunicipalPlanMailer, :notice_submitted)
      .with(an_instance_of(MunicipalPlan::Notice), officer.user.email)
  end

  it "mails every member of the officer group the plan is assigned to" do
    group = create(:municipal_plan_officer_group)
    member = create(:municipal_plan_officer_group_assignment, officer_group: group).officer
    plan.update!(responsible: group)

    expect { submit(email: "anna@example.org", body: "Eine Frage") }
      .to have_enqueued_mail(MunicipalPlanMailer, :notice_submitted)
      .with(an_instance_of(MunicipalPlan::Notice), member.user.email)
      .and not_have_enqueued_mail(MunicipalPlanMailer, :notice_submitted)
      .with(an_instance_of(MunicipalPlan::Notice), officer.user.email)
  end

  it "does not mail the citizen who wrote the notice" do
    expect { submit(email: "anna@example.org", body: "Eine Frage") }
      .not_to have_enqueued_mail(MunicipalPlanMailer, :notice_submitted)
      .with(anything, "anna@example.org")

    expect(plan.notices.count).to eq 1
  end

  it "sends nothing when the notice is refused" do
    expect { submit(email: "anna@example.org", body: "") }
      .not_to have_enqueued_mail(MunicipalPlanMailer, :notice_submitted)

    expect(response).to have_http_status(:unprocessable_entity)
    expect(plan.notices.count).to eq 0
  end

  it "sends nothing when the hidden field is filled in" do
    expect { submit(email: "anna@example.org", body: "Werbung", subtitle: "ich bin ein Bot") }
      .not_to have_enqueued_mail(MunicipalPlanMailer, :notice_submitted)

    expect(plan.notices.count).to eq 0
  end
end

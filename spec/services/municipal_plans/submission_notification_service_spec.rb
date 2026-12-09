require "rails_helper"

describe MunicipalPlans::SubmissionNotificationService do
  let(:officer) { create(:municipal_plan_officer) }
  let(:plan) { create(:municipal_plan, responsible: officer) }
  let(:delivery) { double(deliver_later: true) }

  it "mails every administrator" do
    administrators = create_list(:administrator, 2)

    administrators.each do |administrator|
      expect(MunicipalPlanMailer).to receive(:submitted_for_release)
        .with(plan, administrator.user).and_return(delivery)
    end

    MunicipalPlans::SubmissionNotificationService.call(plan)
  end

  it "also mails the officers with management rights, but not the other officers" do
    manager = create(:municipal_plan_officer, manage_all: true)

    expect(MunicipalPlanMailer).to receive(:submitted_for_release)
      .with(plan, manager.user).once.and_return(delivery)
    expect(MunicipalPlanMailer).not_to receive(:submitted_for_release).with(plan, officer.user)

    MunicipalPlans::SubmissionNotificationService.call(plan)
  end

  it "mails an administrator who is also a manager only once" do
    administrator = create(:administrator)
    create(:municipal_plan_officer, user: administrator.user, manage_all: true)

    expect(MunicipalPlanMailer).to receive(:submitted_for_release)
      .with(plan, administrator.user).once.and_return(delivery)

    MunicipalPlans::SubmissionNotificationService.call(plan)
  end

  it "skips an administrator without an address" do
    create(:administrator).user.update_columns(email: nil)

    expect(MunicipalPlanMailer).not_to receive(:submitted_for_release)

    MunicipalPlans::SubmissionNotificationService.call(plan)
  end

  it "manages without any administrator" do
    expect { MunicipalPlans::SubmissionNotificationService.call(plan) }.not_to raise_error
  end
end

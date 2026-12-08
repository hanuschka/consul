require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

describe "offers:send_reminders" do
  include ActiveJob::TestHelper

  let(:task) { Rake::Task["offers:send_reminders"] }
  let!(:provider) { create(:offer_provider, created_at: Time.zone.local(2026, 11, 1)) }
  let!(:account) { create(:user).tap { |user| provider.add_email(user.email) } }

  before do
    task.reenable
    create(:offer, provider: provider)
    set_setting("offers.reminder_interval", "monthly")
  end

  after { Current.settings = nil }

  def run_task_on(time)
    travel_to(time) do
      task.reenable
      task.invoke
    end
  end

  it "mails provider_reminder to the confirmed accounts once the period has started" do
    expect { run_task_on(Time.zone.local(2026, 12, 1, 8)) }
      .to have_enqueued_mail(OfferMailer, :provider_reminder).with(provider, account).once
      .and output("reminded 1 providers\n").to_stdout

    expect(provider.reload.last_reminded_at).to be_present
  end

  def run_task_quietly_on(time)
    expect { run_task_on(time) }.to output.to_stdout
  end

  it "does not remind the same provider twice in one period" do
    run_task_quietly_on(Time.zone.local(2026, 12, 1, 8))

    expect { run_task_on(Time.zone.local(2026, 12, 2, 8)) }
      .to not_have_enqueued_mail(OfferMailer, :provider_reminder)
      .and output("reminded 0 providers\n").to_stdout
  end

  it "reminds again in the next period" do
    run_task_quietly_on(Time.zone.local(2026, 12, 1, 8))

    expect { run_task_on(Time.zone.local(2027, 1, 1, 8)) }
      .to have_enqueued_mail(OfferMailer, :provider_reminder).with(provider, account).once
      .and output.to_stdout
  end

  it "sends nothing while the interval is off" do
    set_setting("offers.reminder_interval", "off")

    expect { run_task_on(Time.zone.local(2026, 12, 1, 8)) }
      .to not_have_enqueued_mail(OfferMailer, :provider_reminder)
      .and output("reminded 0 providers\n").to_stdout
  end

  # pins today's behaviour: the reminder does not look at whether the offers module is switched on
  it "mails even while the offers module is switched off" do
    set_setting("process.offers", nil)

    expect { run_task_on(Time.zone.local(2026, 12, 1, 8)) }
      .to have_enqueued_mail(OfferMailer, :provider_reminder).with(provider, account)
      .and output.to_stdout
  end

  it "does not remind a provider created in the current period" do
    provider.update_column(:created_at, Time.zone.local(2026, 12, 1, 7))

    expect { run_task_on(Time.zone.local(2026, 12, 15, 8)) }
      .to not_have_enqueued_mail(OfferMailer, :provider_reminder)
      .and output.to_stdout
  end

  # pins today's behaviour: without a confirmed account the provider is not marked and is tried every day
  it "mails nobody and tries again next day when the provider has no confirmed account" do
    provider.provider_users.destroy_all
    provider.add_email("pending@provider.example")

    expect { run_task_on(Time.zone.local(2026, 12, 1, 8)) }
      .to not_have_enqueued_mail(OfferMailer, :provider_reminder)
      .and output("reminded 0 providers\n").to_stdout

    expect(provider.reload.last_reminded_at).to be_nil

    provider.add_email(account.email)

    expect { run_task_on(Time.zone.local(2026, 12, 2, 8)) }
      .to have_enqueued_mail(OfferMailer, :provider_reminder).with(provider, account).once
      .and output.to_stdout
  end
end

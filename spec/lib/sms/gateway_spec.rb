require "rails_helper"

describe Sms::Gateway do
  before { Sms::Adapters::Log.deliveries.clear }

  it "uses the log adapter in test when no provider is configured" do
    allow(Rails.application.secrets).to receive(:sms).and_return(nil)

    result = Sms::Gateway.deliver(to: "+491711234567", text: "Ihr Code: 1234")

    expect(result).to be_success
    expect(Sms::Adapters::Log.deliveries).to eq [{ to: "+491711234567", text: "Ihr Code: 1234" }]
  end

  it "passes the configuration to the configured adapter" do
    config = { provider: "esendex", sender: "Stadt", esendex: { api_key: "key", account_reference: "EXDE1" } }
    allow(Rails.application.secrets).to receive(:sms).and_return(config)
    adapter = instance_double(Sms::Adapters::Esendex, deliver: Sms::Result.success(message_id: "id-1"))
    allow(Sms::Adapters::Esendex).to receive(:new).and_return(adapter)

    result = Sms::Gateway.deliver(to: "+491711234567", text: "Ihr Code: 1234")

    expect(result.message_id).to eq "id-1"
    expect(Sms::Adapters::Esendex).to have_received(:new).with(hash_including(sender: "Stadt"))
    expect(adapter).to have_received(:deliver).with(to: "+491711234567", text: "Ihr Code: 1234")
  end

  it "fails without sending for an unknown provider" do
    allow(Rails.application.secrets).to receive(:sms).and_return({ provider: "unknown" })

    result = Sms::Gateway.deliver(to: "+491711234567", text: "Ihr Code: 1234")

    expect(result).not_to be_success
    expect(Sms::Adapters::Log.deliveries).to be_empty
  end

  it "reports failures to Sentry without the phone number" do
    allow(Rails.application.secrets).to receive(:sms).and_return({ provider: "unknown" })
    allow(Sentry).to receive(:capture_message)

    Sms::Gateway.deliver(to: "+491711234567", text: "Ihr Code: 1234")

    expect(Sentry).to have_received(:capture_message).with(a_string_including("failed"), level: :error)
    expect(Sentry).not_to have_received(:capture_message).with(a_string_including("1711234567"), anything)
  end

  describe "limits" do
    let(:secrets) { Rails.application.secrets }

    before { allow(Sentry).to receive(:capture_message) }

    def deliver
      Sms::Gateway.deliver(to: "+491711234567", text: "Ihr Code: 123456")
    end

    it "refuses the fourth SMS of the day with a daily limit of 3" do
      allow(secrets).to receive(:sms).and_return({ daily_limit: 3 })

      travel_to(Time.zone.local(2026, 12, 10, 10)) do
        3.times { expect(deliver).to be_success }
        result = deliver

        expect(result).not_to be_success
        expect(result.limit_reached).to eq :daily
        expect(Sms::Adapters::Log.deliveries.size).to eq 3
      end
    end

    it "sends again on the next day after the daily limit was reached" do
      allow(secrets).to receive(:sms).and_return({ daily_limit: 1 })

      travel_to(Time.zone.local(2026, 12, 10, 23, 50)) do
        deliver
        expect(deliver).to be_limit_reached
      end

      travel_to(Time.zone.local(2026, 12, 11, 0, 10)) do
        expect(deliver).to be_success
      end
    end

    it "refuses the fourth SMS of the month with a monthly limit of 3, also on a new day" do
      allow(secrets).to receive(:sms).and_return({ monthly_limit: 3 })

      travel_to(Time.zone.local(2026, 12, 10, 10)) { 2.times { deliver } }

      travel_to(Time.zone.local(2026, 12, 11, 10)) do
        expect(deliver).to be_success
        result = deliver

        expect(result.limit_reached).to eq :monthly
        expect(Sms::Adapters::Log.deliveries.size).to eq 3
      end
    end

    it "sends again in the next month after the monthly limit was reached" do
      allow(secrets).to receive(:sms).and_return({ monthly_limit: 1 })

      travel_to(Time.zone.local(2026, 11, 30, 10)) do
        deliver
        expect(deliver).to be_limit_reached
      end

      travel_to(Time.zone.local(2026, 12, 1, 10)) do
        expect(deliver).to be_success
      end
    end

    it "allows 100 SMS per day and 1,000 per month without configured limits" do
      allow(secrets).to receive(:sms).and_return(nil)

      travel_to(Time.zone.local(2026, 12, 10, 10)) do
        SmsDeliveryCount.create!(day: Date.current, deliveries: 99)
        expect(deliver).to be_success
        expect(deliver.limit_reached).to eq :daily
      end

      travel_to(Time.zone.local(2026, 12, 11, 10)) do
        SmsDeliveryCount.create!(day: Date.new(2026, 12, 1), deliveries: 899)
        expect(deliver).to be_success
        expect(deliver.limit_reached).to eq :monthly
      end
    end

    it "counts SMS the provider rejected" do
      allow(secrets).to receive(:sms).and_return({ provider: "esendex", daily_limit: 1 })
      adapter = instance_double(Sms::Adapters::Esendex, deliver: Sms::Result.failure("HTTP 500"))
      allow(Sms::Adapters::Esendex).to receive(:new).and_return(adapter)

      deliver
      expect(deliver).to be_limit_reached
      expect(adapter).to have_received(:deliver).once
    end

    it "reports a reached limit to Sentry once per day with the instance and the limit" do
      allow(secrets).to receive(:sms).and_return({ daily_limit: 1 })
      allow(secrets).to receive(:server_name).and_return("beteiligung.example.org")

      travel_to(Time.zone.local(2026, 12, 10, 10)) { 4.times { deliver } }
      travel_to(Time.zone.local(2026, 12, 11, 10)) { 3.times { deliver } }

      expect(Sentry).to have_received(:capture_message).with(
        "SMS daily limit reached on beteiligung.example.org",
        level: :warning,
        extra: hash_including(instance: "beteiligung.example.org", limit: :daily)
      ).twice
    end
  end
end

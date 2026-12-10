require "rails_helper"

describe DemoInstance do
  def use_url(url)
    Setting["url"] = url
    Current.settings = nil
  end

  describe ".ensure_instance!" do
    it "runs on the demo" do
      use_url("https://demo.demokratie.today")

      expect { DemoInstance.ensure_instance! }.not_to raise_error
    end

    it "refuses any other instance" do
      use_url("https://www.example.org")

      expect { DemoInstance.ensure_instance! }.to raise_error(DemoInstance::NotDemoInstance)
    end

    it "can be forced on a developer's machine only, never on staging or production servers" do
      use_url("https://www.example.org")

      expect { DemoInstance.ensure_instance!(force: true) }.not_to raise_error

      %w[staging preproduction production].each do |environment|
        allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new(environment))

        expect { DemoInstance.ensure_instance!(force: true) }.to raise_error(DemoInstance::NotDemoInstance)
      end
    end
  end

  describe ".baseline_at" do
    it "keeps the time of the last build" do
      expect(DemoInstance.baseline_at).to be nil

      DemoInstance.baseline_at = Time.zone.local(2026, 12, 10, 3, 45)

      expect(DemoInstance.baseline_at).to eq Time.zone.local(2026, 12, 10, 3, 45)
    end
  end
end

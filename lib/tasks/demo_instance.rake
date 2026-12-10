# Sample content of the demo instance (demo.demokratie.today). Both tasks refuse to run on
# any other instance; outside production DEMO_INSTANCE_FORCE=1 runs them on a local copy.
namespace :demo_instance do
  desc "Builds the demo's sample content and navigation, and takes the current state as baseline"
  task seed: :environment do
    DemoInstance.ensure_instance!(force: ENV["DEMO_INSTANCE_FORCE"] == "1")
    DemoInstance::Seeder.call(log: ->(message) { puts message })
    DemoInstance.baseline_at = Time.current
  end

  desc "Removes what visitors added since the last build and builds the sample content again"
  task reset: :environment do
    DemoInstance.ensure_instance!(force: ENV["DEMO_INSTANCE_FORCE"] == "1")
    DemoInstance::Resetter.call(log: ->(message) { puts message })
  end
end

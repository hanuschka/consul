# Sample content of the demo instance (demo.demokratie.today). Both services refuse to run on
# any other instance; only on a developer's machine does DEMO_INSTANCE_FORCE=1 run them on a
# local copy.
namespace :demo_instance do
  desc "Builds the demo's sample content and navigation, and takes the current state as baseline"
  task seed: :environment do
    DemoInstance::Seeder.call(force: ENV["DEMO_INSTANCE_FORCE"] == "1", log: ->(message) { puts message })
    DemoInstance.baseline_at = Time.current
  end

  desc "Removes what visitors added since the last build and builds the sample content again"
  task reset: :environment do
    DemoInstance::Resetter.call(force: ENV["DEMO_INSTANCE_FORCE"] == "1", log: ->(message) { puts message })
  end
end

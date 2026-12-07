require "rails_helper"

describe "projekt_phase_stats:refresh" do
  let(:task) { Rake::Task["projekt_phase_stats:refresh"] }
  let(:service) { instance_double(ProjektPhase::StatsRefreshService, call: nil) }

  before do
    task.reenable
    allow(ProjektPhase::StatsRefreshService).to receive(:new).and_return(service)
  end

  it "runs the stats refresh service" do
    task.invoke

    expect(service).to have_received(:call).once
  end
end

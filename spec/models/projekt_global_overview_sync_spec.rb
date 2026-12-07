require "rails_helper"

describe Projekt, "#perform_sync_update_for_global_overview" do
  include ActiveJob::TestHelper

  let!(:projekt) { create(:projekt) }

  before do
    allow(InternalApiClient).to receive(:active_dt?).and_return(true)
    allow(projekt).to receive(:acceptable_to_be_exported_for_global_overview?).and_return(true)
  end

  it "does nothing on an instance that is not connected to DT" do
    allow(InternalApiClient).to receive(:active_dt?).and_return(false)

    expect { projekt.perform_sync_update_for_global_overview }
      .not_to have_enqueued_job(Projekts::OverviewProjektUpdatedJob)
  end

  it "does nothing for a projekt that does not belong in the global overview" do
    allow(projekt).to receive(:acceptable_to_be_exported_for_global_overview?).and_return(false)
    projekt.update_column(:on_dt_global_overview, false)

    expect { projekt.perform_sync_update_for_global_overview }
      .not_to have_enqueued_job(Projekts::OverviewProjektUpdatedJob)
  end

  it "sends the projekt to DT when it belongs in the global overview" do
    expect { projekt.perform_sync_update_for_global_overview }
      .to have_enqueued_job(Projekts::OverviewProjektUpdatedJob).with(projekt)
  end

  it "keeps updating a projekt DT already has, even when it no longer qualifies" do
    allow(projekt).to receive(:acceptable_to_be_exported_for_global_overview?).and_return(false)
    projekt.update_column(:on_dt_global_overview, true)

    expect { projekt.perform_sync_update_for_global_overview }
      .to have_enqueued_job(Projekts::OverviewProjektUpdatedJob).with(projekt)
  end

  context "when the projekt is hidden" do
    before { projekt.update_column(:hidden_at, Time.current) }

    it "asks DT to remove a projekt DT has and clears the marker" do
      projekt.update_column(:on_dt_global_overview, true)

      expect { projekt.perform_sync_update_for_global_overview }
        .to have_enqueued_job(Projekts::OverviewProjektDestroyedJob).with(projekt.id)

      expect(Projekts::OverviewProjektUpdatedJob).not_to have_been_enqueued
      expect(Projekt.with_hidden.find(projekt.id).on_dt_global_overview).to be false
    end

    it "sends nothing for a projekt DT never had" do
      projekt.update_column(:on_dt_global_overview, false)

      expect { projekt.perform_sync_update_for_global_overview }
        .not_to have_enqueued_job
    end
  end
end

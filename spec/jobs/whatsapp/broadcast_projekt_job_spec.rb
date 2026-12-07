require "rails_helper"

describe Whatsapp::BroadcastProjektJob do
  include ActiveJob::TestHelper

  let(:projekt) { create(:projekt) }

  def batch_jobs
    queue_adapter.enqueued_jobs
      .select { |job| job[:job] == Whatsapp::BroadcastProjektBatchJob }
      .sort_by { |job| job[:at].to_f }
  end

  def batch_account_ids
    batch_jobs.map { |job| job[:args].second }
  end

  before do
    allow(Whatsapp).to receive(:enabled?).and_return(true)
    set_setting("whatsapp.broadcast_template", "new_projekt_notice")
  end

  it "slices the audience into batches of 50, twenty seconds apart" do
    expect(described_class::BATCH_SIZE).to eq(50)
    expect(described_class::BATCH_INTERVAL).to eq(20.seconds)
  end

  describe "the fan-out" do
    before do
      stub_const("Whatsapp::BroadcastProjektJob::BATCH_SIZE", 2)
    end

    let!(:accounts) { create_list(:whatsapp_account, 5) }

    it "enqueues one batch job per slice of subscribers" do
      described_class.perform_now(projekt.id)

      expect(batch_account_ids.map(&:size)).to eq([2, 2, 1])
      expect(batch_account_ids.flatten).to match_array(accounts.map(&:id))
    end

    it "passes the projekt id to every batch" do
      described_class.perform_now(projekt.id)

      expect(batch_jobs.map { |job| job[:args].first }).to eq([projekt.id] * 3)
    end

    it "delays batch n by n times the batch interval" do
      freeze_time do
        described_class.perform_now(projekt.id)

        waits = batch_jobs.map { |job| (job[:at].to_f - Time.current.to_f).round }

        expect(waits).to eq([0, 20, 40])
      end
    end

    it "leaves out accounts that are not subscribed to new projekts" do
      create(:whatsapp_account, notify_new_projekt: false)
      create(:whatsapp_account, :opted_out)
      create(:whatsapp_account, :unverified)
      create(:whatsapp_account, :unlinked)

      described_class.perform_now(projekt.id)

      expect(batch_account_ids.flatten).to match_array(accounts.map(&:id))
    end

    it "marks the broadcast as sent on the projekt" do
      described_class.perform_now(projekt.id)

      projekt.reload

      expect(projekt.whatsapp_broadcast_sent_at).to be_present
      expect(projekt.whatsapp_broadcast_slug).to eq(projekt.page.slug)
      expect(projekt.whatsapp_broadcast_sent_for_current_slug?).to be true
    end

    it "sends nothing a second time for the same projekt and slug" do
      described_class.perform_now(projekt.id)
      first_run = batch_jobs.size

      described_class.perform_now(projekt.id)

      expect(batch_jobs.size).to eq(first_run)
    end

    it "sends again once staff cleared the marker" do
      described_class.perform_now(projekt.id)
      projekt.reload.reset_whatsapp_broadcast!

      described_class.perform_now(projekt.id)

      expect(batch_jobs.size).to eq(6)
    end

    it "sends again when the projekt moved to a new slug" do
      described_class.perform_now(projekt.id)
      projekt.page.update_columns(slug: "a-new-slug")

      described_class.perform_now(projekt.id)

      expect(batch_jobs.size).to eq(6)
    end
  end

  # pins today's behaviour: with nobody subscribed no batch exists, but the projekt is still marked as sent
  it "marks the projekt as sent even when there is no subscriber" do
    described_class.perform_now(projekt.id)

    expect(batch_jobs).to be_empty
    expect(projekt.reload.whatsapp_broadcast_sent_at).to be_present
  end

  describe "guards" do
    before { create(:whatsapp_account) }

    it "does nothing for a projekt that does not exist" do
      described_class.perform_now(0)

      expect(batch_jobs).to be_empty
    end

    it "does nothing while the bot is not enabled" do
      allow(Whatsapp).to receive(:enabled?).and_return(false)

      described_class.perform_now(projekt.id)

      expect(batch_jobs).to be_empty
      expect(projekt.reload.whatsapp_broadcast_sent_at).to be_nil
    end

    it "does nothing without a broadcast template" do
      set_setting("whatsapp.broadcast_template", "")

      described_class.perform_now(projekt.id)

      expect(batch_jobs).to be_empty
      expect(projekt.reload.whatsapp_broadcast_sent_at).to be_nil
    end

    context "with a projekt that is no longer published" do
      let(:projekt) { create(:projekt, :deactivated) }

      it "does nothing" do
        described_class.perform_now(projekt.id)

        expect(batch_jobs).to be_empty
        expect(projekt.reload.whatsapp_broadcast_sent_at).to be_nil
      end
    end

    it "raises when the bot is switched on but this process has no credentials" do
      allow(Whatsapp).to receive(:switched_on?).and_return(true)
      allow(Whatsapp).to receive(:configured?).and_return(false)

      expect { described_class.new.perform(projekt.id) }
        .to raise_error(Whatsapp::MissingCredentialsError)
    end
  end
end

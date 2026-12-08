require "rails_helper"

describe ProjektImports::FromConsulProjektJob do
  let(:source_url) { "https://beteiligung.example.org/projekts/radweg" }
  let(:projekt_import) do
    create(:projekt_import, source_kind: "consul_projekt", source_url: source_url, status: "pending",
                            title_image_mode: "none")
  end
  let(:bundle) do
    {
      "format_version" => 1,
      "projekt" => { "attributes" => { "name" => "Radweg Nord", "total_duration_start" => "2027-01-01",
                                       "total_duration_end" => "2027-06-30" } },
      "phases" => [
        { "source_id" => 11,
          "attributes" => { "type" => "ProjektPhase::ProposalPhase", "start_date" => "2027-01-01",
                            "end_date" => "2027-02-01" },
          "translations" => { "en" => { "phase_tab_name" => "Ideas" }, "de" => { "phase_tab_name" => "Ideen" } } },
        { "source_id" => 12,
          "attributes" => { "type" => "ProjektPhase::VotingPhase", "start_date" => "2027-03-01",
                            "end_date" => "2027-04-01" },
          "translations" => { "en" => { "phase_tab_name" => "Vote" } } }
      ]
    }
  end

  it "keeps the fetched projekt and prepares the fields the admin may change" do
    allow(ProjektImports::FetchConsulBundleService).to receive(:call).with(source_url: source_url)
      .and_return(ServiceResult.success(bundle: bundle))

    described_class.perform_now(projekt_import.id)
    projekt_import.reload

    expect(projekt_import).to have_attributes(status: "chatting", content_locale: "de")
    expect(projekt_import.source_bundle.filename.to_s).to eq "projekt_export.json"
    expect(JSON.parse(projekt_import.source_bundle.download)).to eq bundle
    expect(projekt_import.overlay).to eq(
      "name" => "Radweg Nord",
      "starts_at" => "2027-01-01",
      "ends_at" => "2027-06-30",
      "phase_names" => [
        { "source_id" => 11, "name" => "Ideen", "type" => "ProjektPhase::ProposalPhase",
          "starts_at" => "2027-01-01", "ends_at" => "2027-02-01" },
        { "source_id" => 12, "name" => "Vote", "type" => "ProjektPhase::VotingPhase",
          "starts_at" => "2027-03-01", "ends_at" => "2027-04-01" }
      ]
    )
  end

  it "fails the import at the fetch step when the projekt cannot be fetched" do
    allow(ProjektImports::FetchConsulBundleService).to receive(:call).and_return(
      ServiceResult.failure(error: "Das Projekt konnte nicht abgerufen werden.",
                            error_details: { "reason" => "unreachable", "source_url" => source_url })
    )

    described_class.perform_now(projekt_import.id)
    projekt_import.reload

    expect(projekt_import).to have_attributes(status: "failed", failure_stage: "fetch_bundle",
                                              error_message: "Das Projekt konnte nicht abgerufen werden.")
    expect(projekt_import.error_details).to eq("reason" => "unreachable", "source_url" => source_url)
    expect(projekt_import.source_bundle).not_to be_attached
    expect(projekt_import).to be_retryable
  end
end

require "rails_helper"

describe ProjektImports::ExecuteImportJob, "for a projekt from another instance" do
  let(:importer) { create(:administrator).user }
  let(:source) { create(:projekt, name: "Radweg Nord", activated: true) }
  let!(:source_phase) { create(:proposal_phase, projekt: source) }

  before do
    I18n.with_locale(:de) { source_phase.update!(phase_tab_name: "Ideen") }
  end

  def exported_bundle
    JSON.parse(Projekts::SerializeForExport.call(source: source).to_json)
  end

  def import_of(bundle)
    projekt_import = create(:projekt_import, user: importer, source_kind: "consul_projekt",
                                             source_url: "https://beteiligung.example.org/projekts/radweg",
                                             status: "chatting", title_image_mode: "none", content_locale: "de")
    if bundle
      projekt_import.source_bundle.attach(io: StringIO.new(bundle.to_json), filename: "projekt_export.json",
                                          content_type: "application/json")
      overlay = ProjektImports::BuildBundleOverlayService.call(bundle: bundle, locale: "de").data[:overlay]
      projekt_import.update!(source_overlay: overlay)
    end
    projekt_import
  end

  def run(projekt_import)
    described_class.perform_now(projekt_import.id)
    projekt_import.reload
  end

  it "builds an inactive projekt of the importer's own, outside any parent" do
    projekt_import = run(import_of(exported_bundle))
    projekt = projekt_import.projekt

    expect(projekt_import).to have_attributes(status: "completed", image_status: "image_skipped",
                                              submit_stage: "copying_projekt", error_message: nil)
    expect(projekt_import.created_projekt_ids).to eq [projekt.id]
    expect(projekt).not_to eq source
    expect(projekt).to have_attributes(name: "Radweg Nord", activated: false, author: importer, parent_id: nil)
    expect(projekt.projekt_phases.map(&:type)).to eq ["ProjektPhase::ProposalPhase"]
  end

  it "writes the admin's changes from the review step onto the projekt" do
    projekt_import = import_of(exported_bundle)
    phase_names = projekt_import.overlay["phase_names"].map { |entry| entry.merge("name" => "Vorschläge") }
    projekt_import.apply_overlay!("name" => "Radweg Süd", "starts_at" => "2027-02-01",
                                  "ends_at" => "2027-07-31", "phase_names" => phase_names)

    projekt = run(projekt_import).projekt

    expect(projekt).to have_attributes(name: "Radweg Süd", total_duration_start: Date.new(2027, 2, 1),
                                       total_duration_end: Date.new(2027, 7, 31))
    expect(projekt.page.title).to eq "Radweg Süd"
    expect(I18n.with_locale(:de) { projekt.projekt_phases.sole.phase_tab_name }).to eq "Vorschläge"
    expect(projekt_import.warnings).to be_empty
  end

  it "completes with a warning naming a renamed phase that could not be saved, applying the rest" do
    projekt_import = import_of(exported_bundle)
    phase_names = projekt_import.overlay["phase_names"].map { |entry| entry.merge("name" => "Vorschläge") }
    projekt_import.apply_overlay!("name" => "Radweg Süd", "phase_names" => phase_names)
    allow_any_instance_of(ProjektPhase).to receive(:update!).and_wrap_original do |original, *arguments|
      if arguments.first == { phase_tab_name: "Vorschläge" }
        raise ActiveRecord::RecordNotSaved, "phase locked"
      end

      original.call(*arguments)
    end

    run(projekt_import)

    expect(projekt_import.status).to eq "completed"
    expect(projekt_import.projekt.name).to eq "Radweg Süd"
    expect(I18n.with_locale(:de) { projekt_import.projekt.projekt_phases.sole.phase_tab_name }).to eq "Ideen"
    expect(projekt_import.warnings.map { |warning| warning["message"] }).to eq [
      I18n.t(
        "adm.projekts.imports.warnings.review_change_not_applied.phase_name",
        requested: "Vorschläge",
        current: "Ideen"
      )
    ]
  end

  it "completes with a warning about an end date it cannot read, keeping the source's" do
    projekt_import = import_of(exported_bundle)
    projekt_import.apply_overlay!("starts_at" => "2027-02-01", "ends_at" => "2027-02-30")

    projekt = run(projekt_import).projekt

    expect(projekt_import.status).to eq "completed"
    expect(projekt).to have_attributes(
      total_duration_start: Date.new(2027, 2, 1),
      total_duration_end: source.total_duration_end
    )
    expect(projekt_import.warnings.map { |warning| warning["message"] })
      .to eq [I18n.t("adm.projekts.imports.warnings.review_change_not_applied.ends_at")]
  end

  it "arrives with placeholders where the source showed its own pictures" do
    source.page.update!(content: '<p>Plan</p><img src="/rails/active_storage/blobs/abc/plan.png" ' \
                                 'width="300" height="200">')

    content = run(import_of(exported_bundle)).projekt.page.content

    expect(content).to include("https://placehold.co/300x200")
    expect(content).not_to include("active_storage")
  end

  it "points phase links with the address the projekt was fetched from at the phases of the copy" do
    source.page.update!(
      content: %(<a href="https://beteiligung.example.org/#{source.page.slug}?projekt_phase_id=#{source_phase.id}">) +
               "Mitmachen</a>"
    )

    projekt = run(import_of(exported_bundle)).projekt

    expect(projekt.page.content).to include(
      %(href="#{projekt.page.full_url}?projekt_phase_id=#{projekt.projekt_phases.sole.id}")
    )
  end

  it "fails without building anything when the fetched projekt is gone" do
    projekt_import = import_of(nil)

    expect { run(projekt_import) }.not_to change { Projekt.count }

    expect(projekt_import).to have_attributes(
      status: "failed", failure_stage: "copy_projekt",
      error_message: I18n.t("adm.projekts.imports.errors.consul_projekt.bundle_missing")
    )
  end

  it "keeps the started projekt when the copy fails and names it on the import" do
    projekt_import = import_of(exported_bundle.merge("format_version" => 2))

    run(projekt_import)
    shell = Projekt.find(projekt_import.error_details["created_projekt_id"])

    expect(projekt_import).to have_attributes(status: "failed", failure_stage: "copy_projekt",
                                              error_message: "unsupported export format version 2")
    expect(shell).to have_attributes(name: "Radweg Nord", activated: false, author: importer)
    expect(projekt_import.created_projekt_ids).to eq [shell.id]
  end

  it "warns about every file that could not be carried over" do
    projekt = create(:projekt)
    allow(ProjektImports::CopyConsulProjektService).to receive(:call)
      .and_return(ServiceResult.success(projekt: projekt, skipped_blobs: ["plan.pdf"]))

    projekt_import = run(import_of(exported_bundle))

    expect(projekt_import.status).to eq "completed"
    expect(projekt_import.warnings.map { |warning| warning["message"] })
      .to eq [I18n.t("adm.projekts.imports.warnings.blob_skipped", name: "plan.pdf")]
  end
end

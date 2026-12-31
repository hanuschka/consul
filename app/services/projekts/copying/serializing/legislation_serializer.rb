class Projekts::Copying::Serializing::LegislationSerializer < ApplicationService
  def initialize(source_phase:)
    @source_phase = source_phase
  end

  def call
    process = Legislation::Process.find_by(projekt_phase_id: source_phase.id)
    return nil if process.blank?

    attachable_node(process).merge(
      "draft_versions" => process.draft_versions.map { |draft_version| attachable_node(draft_version) }
    )
  end

  private

    attr_reader :source_phase

    def attachable_node(record)
      Projekts::Copying::Serializing::RecordSerializer
        .call(record)
        .merge(Projekts::Copying::Serializing::AttachableSerializer.call(record: record))
    end
end

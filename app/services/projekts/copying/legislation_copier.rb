class Projekts::Copying::LegislationCopier < ApplicationService
  def initialize(node:, copy_phase:, record_copier:)
    @node = node
    @copy_phase = copy_phase
    @record_copier = record_copier
  end

  def call
    return if node.blank?

    copy_process = record_copier.overwrite_or_copy(
      titled_node,
      Legislation::Process.find_by(projekt_phase_id: copy_phase.id),
      attributes: { projekt_phase_id: copy_phase.id, projekt_id: copy_phase.projekt_id }
    )
    record_copier.copy_attachments(node, copy_process)

    Array(node["draft_versions"]).each do |draft_version_node|
      copy = record_copier.copy_record(
        draft_version_node, attributes: { legislation_process_id: copy_process.id }
      )
      record_copier.copy_attachments(draft_version_node, copy)
    end
  end

  private

    attr_reader :node, :copy_phase, :record_copier

    def titled_node
      translations = Hash(node["translations"]).transform_values do |values|
        values.merge("title" => copy_phase.projekt.name)
      end

      node.merge("translations" => translations)
    end
end

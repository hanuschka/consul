class Projekts::Copying::QuestionCopier < ApplicationService
  def initialize(nodes:, copy_phase:, record_copier:)
    @nodes = Array(nodes)
    @copy_phase = copy_phase
    @record_copier = record_copier
  end

  def call
    nodes.each { |node| copy_question(node) }
  end

  private

    attr_reader :nodes, :copy_phase, :record_copier

    def copy_question(node)
      copy = record_copier.copy_record(
        node,
        attributes: { projekt_phase_id: copy_phase.id, projekt_id: copy_phase.projekt_id }
      )

      record_copier.copy_attachments(node, copy)
      record_copier.copy_all(node["options"], attributes: { projekt_question_id: copy.id })
    end
end

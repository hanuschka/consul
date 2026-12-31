class Projekts::Copying::Serializing::QuestionSerializer < ApplicationService
  EXCLUDED_COLUMNS = %w[answers_count].freeze
  QUESTION_REFERENCES = %w[projekt_livestream_id].freeze

  def initialize(source_phase:)
    @source_phase = source_phase
  end

  def call
    ProjektQuestion.where(projekt_phase_id: source_phase.id).order(:id).map do |question|
      question_node(question)
    end
  end

  private

    attr_reader :source_phase

    def question_node(question)
      node = Projekts::Copying::Serializing::RecordSerializer.call(
        question, except: EXCLUDED_COLUMNS, references: QUESTION_REFERENCES
      )

      node
        .merge(Projekts::Copying::Serializing::AttachableSerializer.call(record: question))
        .merge("options" => question.question_options.map { |option| option_node(option) })
    end

    def option_node(option)
      Projekts::Copying::Serializing::RecordSerializer.call(option, except: EXCLUDED_COLUMNS)
    end
end

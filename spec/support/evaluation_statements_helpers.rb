# Invented contributions with statements, as a run would have left them.
module EvaluationStatementsHelpers
  # A read proposal with one statement per label, over its whole text.
  def read_proposal(phase, *labels, theme: nil, description: "Mehr Schatten am See", **attributes)
    proposal = create(:proposal, projekt_phase: phase, admin_accepted: true,
                                 description: description, **attributes)
    text = EvaluationStatements::ContributionText.new(proposal)
    source = phase.evaluation_sources.create!(source: proposal, status: :done, text_digest: text.digest)
    labels.each do |label|
      source.evaluation_statements.create!(start_pos: 0, end_pos: text.text.length,
                                           kind: :problem, label: label,
                                           evaluation_theme: theme, assigned_at: (Time.current if theme))
    end
    proposal
  end

  def statement(label)
    EvaluationStatement.find_by!(label: label)
  end

  # Stubs the model. The block gets the prompt and returns the answer or raises.
  # Returns the prompts sent, in order.
  def stub_evaluation_model
    prompts = []
    chat = instance_double(RubyLLM::Chat)
    allow(chat).to receive_messages(with_instructions: chat, with_schema: chat)
    allow(chat).to receive(:ask) do |prompt|
      prompts << prompt
      RubyLLM::Message.new(role: :assistant, content: yield(prompt).to_json)
    end
    allow(::Ai::RubyLlmFactory).to receive(:chat_for).and_return(chat)
    prompts
  end
end

RSpec.configure { |config| config.include EvaluationStatementsHelpers, :evaluation_statements }

require "rails_helper"

describe Poll::Question do
  let(:poll) { create(:poll) }
  let(:question) { create(:poll_question, poll: poll) }

  describe "#randomize_position_block_reason" do
    it "is nil for an independent root question" do
      expect(question.randomize_position_block_reason).to be_nil
      expect(question).to be_randomize_position_possible
    end

    it "is :bundle for a bundle question" do
      bundle = create(:poll_question, :bundle, poll: poll)

      expect(bundle.randomize_position_block_reason).to eq(:bundle)
      expect(bundle).not_to be_randomize_position_possible
    end

    it "is :bundle for a question nested in a bundle" do
      bundle = create(:poll_question, :bundle, poll: poll)
      nested = create(:poll_question, poll: poll, parent_question: bundle)

      expect(nested.randomize_position_block_reason).to eq(:bundle)
    end

    it "is :contextualization for a contextualized question" do
      source = create(:poll_question, poll: poll)
      question.update!(contextualize_by_poll_question_id: source.id)

      expect(question.randomize_position_block_reason).to eq(:contextualization)
    end

    it "is :contextualization for a question used as a context source" do
      dependent = create(:poll_question, poll: poll)
      dependent.update!(contextualize_by_poll_question_id: question.id)

      expect(question.reload.randomize_position_block_reason).to eq(:contextualization)
    end

    it "is :branching when one of its own answers jumps to another question" do
      target = create(:poll_question, poll: poll)
      create(:poll_question_answer, question: question, next_question_id: target.id)

      expect(question.reload.randomize_position_block_reason).to eq(:branching)
    end

    it "is :branching when an answer of another question jumps to it" do
      other = create(:poll_question, poll: poll)
      create(:poll_question_answer, question: other, next_question_id: question.id)

      expect(question.reload.randomize_position_block_reason).to eq(:branching)
    end
  end

  describe "#inherited_map_layers" do
    def layer_for(mappable, name)
      MapLayer.create!(name: name, mappable: mappable, protocol: "regular", base: false,
                       provider: "https://tiles.example.org/{z}/{x}/{y}.png", show_by_default: true)
    end

    it "uses the poll phase's own layers when the phase has any" do
      layer_for(poll.projekt, "Project layer")
      phase_layer = layer_for(poll.projekt_phase, "Phase layer")

      expect(question.inherited_map_layers).to eq [phase_layer]
    end

    it "uses the project's layers when the poll phase has none" do
      project_layer = layer_for(poll.projekt, "Project layer")

      expect(question.inherited_map_layers).to eq [project_layer]
    end

    it "uses the default layers when neither phase nor project has layers" do
      question
      # Created after the project, so the project does not copy it on creation.
      default_layer = layer_for(nil, "Default")

      expect(question.inherited_map_layers).to eq [default_layer]
    end
  end

  describe "#show_answers_in_columns?" do
    def question_with(vote_type: :unique, **attributes)
      Poll::Question.new(answers_in_columns: true,
                         votation_type: VotationType.new(vote_type: vote_type),
                         **attributes)
    end

    it "is on for single and multiple choice questions with the option set" do
      expect(question_with(vote_type: :unique)).to be_show_answers_in_columns
      expect(question_with(vote_type: :multiple)).to be_show_answers_in_columns
    end

    it "is off when the option is not set" do
      expect(question_with(answers_in_columns: false)).not_to be_show_answers_in_columns
    end

    it "is off when the answers show images" do
      expect(question_with(show_images: true)).not_to be_show_answers_in_columns
    end

    it "is off for rating scale, weighted and map point questions" do
      %i[rating_scale multiple_with_weight map_points].each do |vote_type|
        expect(question_with(vote_type: vote_type)).not_to be_show_answers_in_columns
      end
    end

    it "is off for a question bundle" do
      expect(question_with(bundle_question: true)).not_to be_show_answers_in_columns
    end
  end

  describe "#answers_in_participant_order" do
    let(:question) { Poll::Question.new(id: 42, randomize_answers: true) }
    let(:regular) { (1..5).map { |id| build_answer(id, open_answer: false) } }
    let(:open) { build_answer(6, open_answer: true) }
    let(:answers) { [*regular, open] }

    def build_answer(id, open_answer:)
      Poll::Question::Answer.new(id: id, open_answer: open_answer)
    end

    it "keeps the open answer last for every participant" do
      orders = (1..20).map { |number| question.answers_in_participant_order(answers, "participant-#{number}") }

      expect(orders.map(&:last)).to all(eq(open))
      expect(orders.map { |order| order.first(5) }).to all(match_array(regular))
    end

    it "returns the same order for the same participant" do
      expect(question.answers_in_participant_order(answers, "participant-a"))
        .to eq(question.answers_in_participant_order(answers, "participant-a"))
    end

    it "varies the order between participants" do
      orders = (1..20).map do |number|
        question.answers_in_participant_order(answers, "participant-#{number}").map(&:id)
      end

      expect(orders.uniq.size).to be > 1
    end

    it "leaves the configured order untouched when randomization is off" do
      question.randomize_answers = false

      expect(question.answers_in_participant_order(answers, "participant-a")).to eq(answers)
    end

    it "is not possible for a rating scale question" do
      question.votation_type = VotationType.new(vote_type: :rating_scale)

      expect(question).not_to be_randomize_answers_possible
    end

    it "leaves the order untouched for a rating scale even when the flag is set" do
      question.votation_type = VotationType.new(vote_type: :rating_scale)

      expect(question.answers_in_participant_order(answers, "participant-a")).to eq(answers)
    end

    it "does not mutate the collection it is given" do
      original = answers.dup

      question.answers_in_participant_order(answers, "participant-a")

      expect(answers).to eq(original)
    end
  end

  describe "#regenerate_contexted_clones" do
    let(:target_locale) { (I18n.available_locales - [MachineTranslation.source_locale]).first }
    let(:source) { create(:poll_question, poll: poll) }
    let!(:template) do
      create(:poll_question, poll: poll, contextualize_by_poll_question_id: source.id)
    end

    it "writes the clone's answers in the source locale, whatever locale the admin is browsing" do
      answer = create(:poll_question_answer, question: template, title: "Source title")
      Globalize.with_locale(target_locale) { answer.update!(title: "Translated title") }
      create(:poll_question_answer, question: source)

      I18n.with_locale(target_locale) { template.regenerate_contexted_clones }

      clone_answer = template.contexted_clones.reload.first.question_answers.first
      titles = clone_answer.translations.pluck(:locale, :title)

      expect(titles).to include([MachineTranslation.source_locale.to_s, "Source title"])
    end

    context "when content is translated by machine" do
      let(:matrix) do
        create(:poll_question, :matrix, poll: poll, contextualize_by_poll_question_id: source.id)
      end

      def translate(record, values)
        MachineTranslation.suppress do
          Globalize.with_locale(target_locale) { record.update!(values) }
        end
      end

      def wordings(record)
        record.translations.order(:created_at, :id).pluck(:locale, :title)
      end

      before do
        allow(Deepl).to receive(:configured?).and_return(true)
        allow_any_instance_of(RemoteTranslation).to receive(:enqueue_remote_translation)
        Polls::MatrixBuilder.new(matrix, rows: "Parking\nCycling", answers: "good\nbad",
                                         vote_type: "unique").call
        translate(matrix, title: "Übersetzte Frage")
        matrix.rows.zip(%w[Parken Radfahren]) { |row, title| translate(row, title: title) }
        matrix.question_answers.zip(%w[gut schlecht]) { |answer, title| translate(answer, title: title) }
        create(:poll_question_answer, question: source)
      end

      it "never has the authored wording of a clone translated back" do
        matrix.reload.regenerate_contexted_clones

        clone = matrix.contexted_clones.reload.first
        records = [clone, *clone.rows, *clone.question_answers]
        back = RemoteTranslation.where(remote_translatable: records,
                                       locale: [MachineTranslation.source_locale.to_s, target_locale.to_s])

        expect(back).to be_empty
      end

      it "gives the clone every language of the question, its rows and its answers" do
        matrix.reload
        I18n.with_locale(target_locale) { matrix.regenerate_contexted_clones }

        clone = matrix.contexted_clones.reload.first

        expect(wordings(clone)).to eq wordings(matrix)
        expect(clone.rows.map { |row| wordings(row) }).to eq(matrix.rows.map { |row| wordings(row) })
        expect(clone.question_answers.map { |answer| wordings(answer) })
          .to eq(matrix.question_answers.map { |answer| wordings(answer) })
      end
    end

    it "gives the clone of a matrix question its rows" do
      matrix = create(:poll_question, :matrix, poll: poll, contextualize_by_poll_question_id: source.id)
      Polls::MatrixBuilder.new(matrix, rows: "Parken\nRadwege", answers: "gut\nschlecht", vote_type: "unique").call
      create(:poll_question_answer, question: source)

      matrix.regenerate_contexted_clones

      clone = matrix.contexted_clones.reload.first
      expect(clone).to be_matrix_question
      expect(clone.rows.map(&:title)).to eq %w[Parken Radwege]
      expect(clone.question_answers.map(&:title)).to match_array %w[gut schlecht]
    end

    it "gives a matrix inside a bundle its rows in each copy of the bundle" do
      bundle = create(:poll_question, :bundle, poll: poll, contextualize_by_poll_question_id: source.id)
      matrix = create(:poll_question, :matrix, poll: poll, parent_question: bundle)
      Polls::MatrixBuilder.new(matrix, rows: "Kita\nSchule", answers: "gut\nschlecht",
                                       vote_type: "unique").call
      child = create(:poll_question_answer, question: source, title: "Erstes Kind")

      bundle.reload.regenerate_contexted_clones

      clone = bundle.contexted_clones.reload.sole
      matrix_clone = clone.nested_questions.sole
      expect(clone.context).to eq child
      expect(matrix_clone).not_to eq matrix
      expect(matrix_clone).to be_matrix_question
      expect(matrix_clone.rows.map(&:title)).to eq %w[Kita Schule]
      expect(matrix_clone.question_answers.map(&:title)).to eq %w[gut schlecht]
      expect(matrix.reload.rows.map(&:title)).to eq %w[Kita Schule]
    end
  end

  describe ".in_configured_order" do
    let!(:first) { create(:poll_question, poll: poll, given_order: 1) }
    let!(:source) { create(:poll_question, poll: poll, given_order: 2) }
    let!(:template) do
      create(:poll_question, poll: poll, given_order: 3, contextualize_by_poll_question_id: source.id)
    end
    let!(:last) { create(:poll_question, poll: poll, given_order: 4) }

    before do
      create(:poll_question_answer, question: source)
      template.regenerate_contexted_clones
    end

    it "positions a contexted clone by the given_order of its template" do
      clone = template.contexted_clones.reload.first
      clone.update_column(:given_order, 99)

      ordered = poll.questions.root_questions.in_configured_order.pluck(:id)

      expect(ordered).to eq([first.id, source.id, template.id, clone.id, last.id])
    end

    it "keeps questions without a template on their own given_order" do
      ordered = poll.questions.root_questions.in_configured_order.pluck(:id)

      expect(ordered.first(3)).to eq([first.id, source.id, template.id])
      expect(ordered.last).to eq(last.id)
    end
  end

  describe "randomize_position" do
    it "keeps the flag on an independent root question" do
      question.update!(randomize_position: true)

      expect(question.reload.randomize_position).to be true
    end

    it "clears the flag on save once the question is no longer eligible" do
      question.update!(randomize_position: true)

      question.update!(bundle_question: true)

      expect(question.reload.randomize_position).to be false
    end

    it "cannot be set on a question that is already ineligible" do
      bundle = create(:poll_question, :bundle, poll: poll)

      bundle.update!(randomize_position: true)

      expect(bundle.reload.randomize_position).to be false
    end
  end
end
